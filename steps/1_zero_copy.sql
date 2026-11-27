-- Step 1: ZERO-COPY
-- One query joins four sources that live in four different places and formats:
--   1. IMDb title basics   gzipped TSV over HTTPS (about 230 MB, 12M titles)
--   2. IMDb ratings        gzipped TSV over HTTPS
--   3. Wikidata            SPARQL endpoint returning CSV: every film tagged "Christmas film"
--   4. Google Sheet        the family's "already watched" list
--   5. A local CSV         the "suspects": movies people argue about (Die Hard...)
-- Nothing is downloaded to disk first and nothing is loaded into a staging area.

-- Wikidata wants an Accept header and a User-Agent; an HTTP secret adds them per host.
.output /dev/null
CREATE OR REPLACE TEMPORARY SECRET wikidata (
    TYPE http,
    SCOPE 'https://query.wikidata.org',
    EXTRA_HTTP_HEADERS MAP {'Accept': 'text/csv', 'User-Agent': 'xmas-movie-planner/1.0 (DuckDB demo)'}
);
.output

-- The SPARQL endpoint streams its answer without a fixed length, so fetch each file in one go.
SET force_download = true;

SET VARIABLE sparql = '
SELECT ?imdb (SAMPLE(?a) AS ?article) (SAMPLE(?mpaLabel) AS ?mpa) (SAMPLE(?tmdb) AS ?tmdb_id) WHERE {
  ?film wdt:P136 wd:Q28026639; wdt:P345 ?imdb.
  OPTIONAL { ?a schema:about ?film; schema:isPartOf <https://en.wikipedia.org/>. }
  OPTIONAL { ?film wdt:P1657 ?m. ?m rdfs:label ?mpaLabel. FILTER(LANG(?mpaLabel) = "en") }
  OPTIONAL { ?film wdt:P4947 ?tmdb. }
} GROUP BY ?imdb';

CREATE OR REPLACE TABLE movies AS
WITH basics AS (
    FROM read_csv('https://datasets.imdbws.com/title.basics.tsv.gz',
                  delim = '\t', quote = '', nullstr = '\N', header = true)
    WHERE titleType IN ('movie', 'tvMovie')
),
ratings AS (
    FROM read_csv('https://datasets.imdbws.com/title.ratings.tsv.gz',
                  delim = '\t', quote = '', nullstr = '\N', header = true)
),
wikidata AS (
    FROM read_csv('https://query.wikidata.org/sparql?query=' || url_encode(getvariable('sparql')))
),
suspects AS (
    FROM read_csv('seeds/suspects.csv')
),
watched AS (
    SELECT DISTINCT tconst FROM sheet_watched   -- only "seen it", not who or when (that is private, step 6)
)
SELECT
    b.tconst,
    b.primaryTitle                         AS title,
    b.startYear                            AS year,
    b.runtimeMinutes                       AS runtime_minutes,
    string_split(b.genres, ',')            AS genres,
    r.averageRating                        AS rating,
    r.numVotes                             AS votes,
    w.imdb IS NOT NULL                     AS is_wikidata_christmas,
    w.mpa                                  AS mpa_rating,
    coalesce(s.wiki_title, regexp_extract(w.article, '/wiki/(.*)$', 1)) AS wiki_title,
    w.tmdb_id,
    s.suspect_group,
    s.why                                  AS suspect_why,
    wa.tconst IS NOT NULL                  AS already_watched
FROM basics b
JOIN ratings r       ON r.tconst = b.tconst
LEFT JOIN wikidata w ON w.imdb   = b.tconst
LEFT JOIN suspects s ON s.tconst = b.tconst
LEFT JOIN watched wa ON wa.tconst = b.tconst
WHERE r.numVotes >= 1000 OR w.imdb IS NOT NULL OR s.tconst IS NOT NULL;

CREATE OR REPLACE VIEW christmas_movies AS
FROM movies WHERE is_wikidata_christmas;

-- What did we get?
SELECT count(*) AS movies,
       count(*) FILTER (is_wikidata_christmas) AS christmas_movies,
       count(*) FILTER (suspect_group = 'disputed') AS disputed,
       count(*) FILTER (already_watched) AS already_watched
FROM movies;

SELECT title, year, runtime_minutes AS min, rating, votes, mpa_rating AS mpa, already_watched AS watched
FROM christmas_movies
ORDER BY votes DESC
LIMIT 12;
