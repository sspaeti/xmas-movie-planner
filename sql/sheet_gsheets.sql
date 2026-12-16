-- Sheet source: the gsheets community extension (needs a build for your DuckDB version
-- and a gsheet secret, see `make xmas-sheet-push` / `make xmas-sheet-pull`).
INSTALL gsheets FROM community;
LOAD gsheets;
CREATE OR REPLACE TEMP VIEW sheet_family  AS FROM read_gsheet(getvariable('sheet_id'), sheet = 'family');
CREATE OR REPLACE TEMP VIEW sheet_watched AS FROM read_gsheet(getvariable('sheet_id'), sheet = 'watched');
