#!/usr/bin/env bash
# Step 7: PIPELINE
# The nightly job: export what the pipeline needs as Parquet, then let dbt build the marts.
# dbt runs on DuckDB through the dbt-duckdb adapter, so the whole pipeline is two tools
# from one `uv sync` and no warehouse. Schedule this target with cron or a GitHub Action.
set -euo pipefail
DUCKDB="${DUCKDB:-.venv/bin/duckdb}"
DBT="${DBT:-.venv/bin/dbt}"
mkdir -p data/export

# Extract: DuckDB as the pipeline's compute engine. Parquet is the hand-over format.
"$DUCKDB" -no-agent -readonly data/planner.duckdb -c "
    COPY (FROM movies WHERE is_wikidata_christmas OR suspect_group IS NOT NULL)
        TO 'data/export/movies.parquet' (FORMAT parquet);
    COPY (FROM 'seeds/wikipedia_pageviews.parquet')
        TO 'data/export/pageviews.parquet' (FORMAT parquet);"

# Transform: dbt builds and tests the models into data/marts.duckdb.
rm -f data/marts.duckdb data/marts.duckdb.wal
"$DBT" build --project-dir dbt --profiles-dir dbt --vars "{export_dir: $(pwd)/data/export}" \
    | grep -E 'OK created|PASS|FAIL|ERROR|WARN|Done\.' | sed -E 's/^.*[0-9]{2}:[0-9]{2}:[0-9]{2} +/  /'

"$DUCKDB" -no-agent -readonly data/marts.duckdb -c "
    SELECT verdict, count(*) AS movies, round(avg(christmas_score)) AS avg_score
    FROM christmas_score GROUP BY verdict ORDER BY avg_score DESC;"
