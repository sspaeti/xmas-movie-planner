-- Step 6: SECURE
-- Ages, roles and who watched what are personal data. They go from the Google Sheet
-- straight into an encrypted DuckDB file (AES-256-GCM). Only first names go to the
-- voting table; ages and watch history never touch the planner, the lake or the Quack server in plaintext.
-- The key comes from the XMAS_KEY environment variable (the Makefile passes it as a variable).
ATTACH 'data/family_private.duckdb' AS private (ENCRYPTION_KEY getvariable('xmas_key'));

CREATE OR REPLACE TABLE private.profiles AS
    SELECT name, role, age, max_minutes, loves_genre FROM sheet_family;

CREATE OR REPLACE TABLE private.watch_history AS
    SELECT tconst, title, watched_on, watched_by FROM sheet_watched;

-- Encrypted or not? DuckDB tells you.
SELECT database_name, encrypted, cipher
FROM duckdb_databases()
WHERE NOT internal
ORDER BY database_name;

-- With the key, it is just another database.
SELECT role, count(*) AS people, min(age) AS youngest, min(max_minutes) AS shortest_attention_span
FROM private.profiles GROUP BY role ORDER BY role;
