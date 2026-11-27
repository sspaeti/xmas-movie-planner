-- Step 3: REACTIVE
-- The living-room voting app is a plain DuckDB file with triggers (new in DuckDB 2.0).
-- Every vote keeps the leaderboard up to date and lands in an audit log.
-- No app code, no scheduler: the database reacts.
ATTACH 'data/living_room.duckdb' AS home;
USE home;

CREATE TABLE candidates AS
    SELECT tconst, title, year, runtime_minutes, array_to_string(genres, ', ') AS genres,
           rating, mpa_rating, wiki_title
    FROM planner.christmas_movies
    WHERE NOT already_watched AND wiki_title <> '' AND runtime_minutes IS NOT NULL
    ORDER BY votes DESC
    LIMIT 24;

-- Only first names leave the family database. Ages and watch history stay private (step 6).
CREATE TABLE voters AS SELECT name FROM sheet_family;

CREATE TABLE votes (
    voter    VARCHAR NOT NULL,
    tconst   VARCHAR NOT NULL,
    stars    INTEGER NOT NULL CHECK (stars BETWEEN 1 AND 5),
    voted_at TIMESTAMP DEFAULT now()
);
CREATE TABLE leaderboard (tconst VARCHAR PRIMARY KEY, title VARCHAR, votes INTEGER, stars INTEGER);
CREATE TABLE vote_audit (logged_at TIMESTAMP, voter VARCHAR, title VARCHAR, action VARCHAR, note VARCHAR);

-- Trigger 1: every new vote updates the leaderboard (statement-level, sees all new rows at once).
CREATE TRIGGER vote_updates_leaderboard
    AFTER INSERT ON votes
    REFERENCING NEW TABLE AS new_votes
    FOR EACH STATEMENT
        MERGE INTO leaderboard AS l
        USING (
            SELECT tconst, any_value(c.title) AS title, count(*) AS votes, sum(stars) AS stars
            FROM new_votes JOIN candidates c USING (tconst)
            GROUP BY tconst
        ) AS n ON l.tconst = n.tconst
        WHEN MATCHED THEN UPDATE SET votes = l.votes + n.votes, stars = l.stars + n.stars
        WHEN NOT MATCHED THEN INSERT VALUES (n.tconst, n.title, n.votes, n.stars);

-- Trigger 2: every new vote is logged, and repeat voters get called out.
CREATE TRIGGER vote_is_audited
    AFTER INSERT ON votes
    REFERENCING NEW TABLE AS new_votes
    FOR EACH STATEMENT
        INSERT INTO vote_audit
        SELECT now(), n.voter, c.title, 'voted ' || repeat('★', n.stars),
               CASE WHEN (SELECT count(*) FROM votes v WHERE v.voter = n.voter AND v.tconst = n.tconst) > 1
                    THEN n.voter || ' voted for ' || c.title || ' again!' END
        FROM new_votes n JOIN candidates c USING (tconst);

-- Trigger 3 + 4: changing your mind is allowed, but it is on the record.
CREATE TRIGGER change_of_mind_is_audited
    AFTER UPDATE ON votes
    REFERENCING OLD TABLE AS old_votes NEW TABLE AS new_votes
    FOR EACH STATEMENT
        INSERT INTO vote_audit
        SELECT now(), n.voter, c.title, 'changed mind',
               repeat('★', o.stars) || ' -> ' || repeat('★', n.stars)
        FROM old_votes o
        JOIN new_votes n ON o.voter = n.voter AND o.tconst = n.tconst AND o.voted_at = n.voted_at
        JOIN candidates c ON c.tconst = n.tconst;

CREATE TRIGGER change_of_mind_updates_leaderboard
    AFTER UPDATE ON votes
    REFERENCING OLD TABLE AS old_votes NEW TABLE AS new_votes
    FOR EACH STATEMENT
        UPDATE leaderboard AS l
        SET stars = l.stars + d.delta
        FROM (
            SELECT n.tconst, sum(n.stars - o.stars) AS delta
            FROM old_votes o JOIN new_votes n ON o.voter = n.voter AND o.tconst = n.tconst AND o.voted_at = n.voted_at
            GROUP BY n.tconst
        ) AS d
        WHERE l.tconst = d.tconst;

SELECT trigger_name, action_timing AS timing, event_manipulation AS event, for_each
FROM duckdb_triggers() ORDER BY trigger_name;

-- Try it: three votes in one statement, one repeat vote, one change of mind.
INSERT INTO votes (voter, tconst, stars)
    SELECT v.voter, c.tconst, v.stars
    FROM (VALUES ('Papa', 'Die Hard', 5), ('Mama', 'The Holiday', 5), ('Grandma', 'It''s a Wonderful Life', 5)) v(voter, title, stars)
    JOIN candidates c USING (title);
INSERT INTO votes (voter, tconst, stars)
    SELECT 'Papa', tconst, 5 FROM candidates WHERE title = 'Die Hard';
UPDATE votes SET stars = 2 WHERE voter = 'Mama';

-- We never touched these two tables ourselves:
SELECT title, votes, stars FROM leaderboard ORDER BY stars DESC;
SELECT strftime(logged_at, '%H:%M:%S') AS at, voter, title, action, note FROM vote_audit ORDER BY logged_at;
