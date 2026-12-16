-- Session state for the duckdb-skills Claude Code plugin (https://github.com/duckdb/duckdb-skills).
-- Every skill restores it with `duckdb -init .duckdb-skills/state.sql`, so
-- `/duckdb-skills:query "what should we watch tonight?"` sees the planner right away.
ATTACH IF NOT EXISTS 'data/planner.duckdb' AS planner (READ_ONLY);
USE planner;
