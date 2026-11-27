-- Sheet source: local seed CSVs (fallback when the Google Sheet is empty or offline).
CREATE OR REPLACE TEMP VIEW sheet_family  AS FROM read_csv('seeds/family.csv');
CREATE OR REPLACE TEMP VIEW sheet_watched AS FROM read_csv('seeds/watched.csv');
