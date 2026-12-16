-- Step 2: LAKEHOUSE
-- A DuckLake on local disk (swap DATA_PATH for s3://... and nothing else changes).
-- We replay December day by day: one commit per day of Wikipedia pageviews.
-- Then we time travel: what did "Christmas fever" look like on Dec 1 vs Dec 24?
INSTALL ducklake;
ATTACH 'ducklake:data/lake.ducklake' AS lake (DATA_PATH 'data/lake/');

.output /dev/null
-- Commit 1: today's movie catalog (IMDb ratings change daily, so this is a real snapshot).
BEGIN;
CREATE TABLE lake.movies AS
    SELECT tconst, title, year, runtime_minutes, genres, rating, votes, current_date AS snapshot_date
    FROM movies WHERE is_wikidata_christmas OR suspect_group IS NOT NULL;
CALL lake.set_commit_message('xmas-planner', 'IMDb + Wikidata snapshot ' || current_date);
COMMIT;

CREATE TABLE lake.fever (day DATE, tconst VARCHAR, title VARCHAR, views BIGINT);

-- Commits 2..n: one per December day. DuckDB writes its own replay script.
CREATE OR REPLACE TEMP TABLE december AS
    SELECT p.day, p.tconst, m.title, p.views
    FROM 'seeds/wikipedia_pageviews.parquet' p
    JOIN movies m USING (tconst)
    WHERE month(p.day) = 12 AND day(p.day) <= 25;

COPY (
    SELECT format('BEGIN; INSERT INTO lake.fever FROM december WHERE day = DATE ''{0}''; CALL lake.set_commit_message(''xmas-planner'', ''pageviews {0}''); COMMIT;', day)
    FROM (SELECT DISTINCT day FROM december) ORDER BY day
) TO 'data/replay_december.sql' (FORMAT csv, HEADER false, QUOTE '');
.read data/replay_december.sql
.output

-- Every commit is a snapshot.
SELECT count(*) AS snapshots, min(snapshot_id) AS first_id, max(snapshot_id) AS last_id FROM lake.snapshots();
SELECT snapshot_id, commit_message FROM lake.snapshots() WHERE commit_message IS NOT NULL ORDER BY snapshot_id LIMIT 4;

-- Time travel: look up the snapshot ids by commit message, then query the table AT that version.
SET VARIABLE v_dec01 = (SELECT snapshot_id FROM lake.snapshots() WHERE commit_message LIKE 'pageviews %-12-01');
SET VARIABLE v_dec24 = (SELECT snapshot_id FROM lake.snapshots() WHERE commit_message LIKE 'pageviews %-12-24');

WITH dec01 AS (
    SELECT title, sum(views) AS views FROM lake.fever AT (VERSION => getvariable('v_dec01')) GROUP BY title
), dec24 AS (
    SELECT title, sum(views) AS views, max(views) FILTER (day = (SELECT max(day) FROM lake.fever AT (VERSION => getvariable('v_dec24')))) AS views_dec24
    FROM lake.fever AT (VERSION => getvariable('v_dec24')) GROUP BY title
)
SELECT title,
       dec01.views                                  AS views_on_dec_1,
       views_dec24                                  AS views_on_dec_24,
       round(views_dec24 / nullif(dec01.views, 0), 1) || 'x'   AS fever,
       bar(views_dec24, 0, (SELECT max(views_dec24) FROM dec24), 30) AS christmas_eve
FROM dec24 JOIN dec01 USING (title)
ORDER BY views_dec24 DESC
LIMIT 12;

-- Change feed: exactly which rows did the Dec 24 commit add?
SELECT change_type, count(*) AS rows, sum(views) AS views
FROM lake.table_changes('fever', getvariable('v_dec24'), getvariable('v_dec24'))
GROUP BY change_type;
