#!/usr/bin/env bash
# Refresh seeds/wikipedia_pageviews.parquet: daily Wikipedia pageviews for one year
# for the top Christmas movies and the "suspects" (one request per article).
#
# `make xmas` does NOT call this; it uses the committed Parquet snapshot so the demo is
# fast and never hits a rate limit. Run `make xmas-pageviews` to refresh the snapshot.
# DuckDB writes the URL list, curl fetches politely, DuckDB turns the JSON into Parquet.
set -euo pipefail
DUCKDB="${DUCKDB:-.venv/bin/duckdb}"
YEAR="${PAGEVIEW_YEAR:-2025}"
TOP_N="${PAGEVIEW_TOP_N:-40}"
UA="${PAGEVIEW_USER_AGENT:-xmas-movie-planner/1.0 (DuckDB demo)}"
OUT=data/raw/pageviews
mkdir -p "$OUT"

"$DUCKDB" -no-agent -readonly data/planner.duckdb -noheader -csv -c "
WITH picked AS (
    (FROM christmas_movies WHERE wiki_title IS NOT NULL AND wiki_title <> '' ORDER BY votes DESC LIMIT $TOP_N)
    UNION
    (FROM movies WHERE suspect_group IS NOT NULL)
)
SELECT tconst || '.json',
       'https://wikimedia.org/api/rest_v1/metrics/pageviews/per-article/en.wikipedia/all-access/user/'
       || replace(wiki_title, '/', '%2F') || '/daily/${YEAR}010100/${YEAR}123100'
FROM picked ORDER BY ALL;" > "$OUT/urls.csv"

total=$(wc -l < "$OUT/urls.csv"); fetched=0; failed=0
while IFS=, read -r file url; do
    [ -s "$OUT/$file" ] && continue
    for attempt in 1 2 3 4 5 6; do
        code=$(curl -s -m 30 -A "$UA" -D "$OUT/.headers" -o "$OUT/.tmp" -w '%{http_code}' "$url" || echo 000)
        if [ "$code" = 200 ]; then mv "$OUT/.tmp" "$OUT/$file"; fetched=$((fetched + 1)); break; fi
        if [ "$code" = 404 ]; then echo "  no pageviews for $file (404)"; failed=$((failed + 1)); break; fi
        wait=$(grep -i '^retry-after:' "$OUT/.headers" | tr -dc '0-9' || true)   # 429: do as we are told
        wait=${wait:-10}; [ "$wait" -gt 90 ] && wait=90
        echo "  rate limited, waiting ${wait}s ($fetched/$total done)"
        sleep "$wait"
        [ "$attempt" = 6 ] && failed=$((failed + 1))
    done
    sleep 1
done < "$OUT/urls.csv"
rm -f "$OUT/.tmp" "$OUT/.headers"
echo "pageviews: $total articles wanted, $fetched fetched now, $failed failed, rest cached"

"$DUCKDB" -no-agent -c "
COPY (
    SELECT regexp_extract(filename, '(tt\d+)\.json', 1)      AS tconst,
           i.article                                          AS wiki_title,
           strptime(i.timestamp, '%Y%m%d%H')::DATE            AS day,
           i.views                                            AS views
    FROM read_json('$OUT/tt*.json', filename = true), UNNEST(items) AS t(i)
    ORDER BY tconst, day
) TO 'seeds/wikipedia_pageviews.parquet' (FORMAT parquet, COMPRESSION zstd);
SELECT count(DISTINCT tconst) AS movies, count(*) AS rows, min(day) AS first_day, max(day) AS last_day
FROM 'seeds/wikipedia_pageviews.parquet';"
