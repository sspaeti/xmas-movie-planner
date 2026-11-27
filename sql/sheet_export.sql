-- Sheet source: the public Google Sheet, read over HTTPS as CSV (no login, works on DuckDB 2.0).
-- The sheet must be shared as "anyone with the link can view".
CREATE OR REPLACE TEMP VIEW sheet_family AS
FROM read_csv('https://docs.google.com/spreadsheets/d/' || getvariable('sheet_id') || '/gviz/tq?tqx=out:csv&sheet=family');
CREATE OR REPLACE TEMP VIEW sheet_watched AS
FROM read_csv('https://docs.google.com/spreadsheets/d/' || getvariable('sheet_id') || '/gviz/tq?tqx=out:csv&sheet=watched');
