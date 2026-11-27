-- Append today's IMDb ratings for all Christmas movies and suspects to the DuckLake.
-- Run it daily (cron, GitHub Action) through December and step 2's time travel
-- works on real IMDb history: FROM lake.imdb_ratings AT (TIMESTAMP => '2026-12-01').
.output /dev/null
INSTALL ducklake;
ATTACH 'data/planner.duckdb' AS planner (READ_ONLY);
ATTACH 'ducklake:data/lake.ducklake' AS lake (DATA_PATH 'data/lake/');

CREATE TABLE IF NOT EXISTS lake.imdb_ratings (snapshot_date DATE, tconst VARCHAR, rating DOUBLE, votes BIGINT);

BEGIN;
DELETE FROM lake.imdb_ratings WHERE snapshot_date = current_date;   -- rerunning the same day is safe
INSERT INTO lake.imdb_ratings
    SELECT current_date, r.tconst, r.averageRating, r.numVotes
    FROM read_csv('https://datasets.imdbws.com/title.ratings.tsv.gz',
                  delim = '\t', quote = '', nullstr = '\N', header = true) r
    WHERE r.tconst IN (SELECT tconst FROM planner.movies WHERE is_wikidata_christmas OR suspect_group IS NOT NULL);
CALL lake.set_commit_message('xmas-planner', 'IMDb ratings ' || current_date);
COMMIT;
.output

SELECT snapshot_date, count(*) AS movies, sum(votes) AS total_votes
FROM lake.imdb_ratings GROUP BY snapshot_date ORDER BY snapshot_date;
