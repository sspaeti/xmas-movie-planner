-- Sheet source: CSVs pulled from the Google Sheet by the gsheets extension (`make xmas-sheet-pull`).
CREATE OR REPLACE TEMP VIEW sheet_family  AS FROM read_csv('data/sheet/family.csv');
CREATE OR REPLACE TEMP VIEW sheet_watched AS FROM read_csv('data/sheet/watched.csv');
