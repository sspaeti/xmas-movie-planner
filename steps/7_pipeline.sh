#!/usr/bin/env bash
# Step 7: PIPELINE
# The nightly job: export what the pipeline needs as Parquet, then let dbt build the marts.
# dbt v2 (the Rust "Fusion" engine) ships with a built-in DuckDB adapter, so the whole
# pipeline is two binaries and no warehouse. Schedule this target with cron or a GitHub Action.
set -euo pipefail
DUCKDB="${DUCKDB:-.bin/duckdb}"
DBT="${DBT:-dbt}"
mkdir -p data/export

# Extract: DuckDB as the pipeline's compute engine. Parquet is the hand-over format.
"$DUCKDB" -no-agent -readonly data/planner.duckdb -c "
    COPY (FROM movies WHERE is_wikidata_christmas OR suspect_group IS NOT NULL)
        TO 'data/export/movies.parquet' (FORMAT parquet);
    COPY (FROM 'seeds/wikipedia_pageviews.parquet')
        TO 'data/export/pageviews.parquet' (FORMAT parquet);"

# Transform: dbt builds and tests the models into data/marts.duckdb.
rm -f data/marts.duckdb data/marts.duckdb.wal
if command -v "$DBT" > /dev/null 2>&1; then
    "$DBT" build --project-dir dbt --profiles-dir dbt --vars "{export_dir: $(pwd)/data/export}"
else
    echo "dbt not found (install: make xmas-install-dbt). Falling back to plain DuckDB:"
    scripts/run_models.sh
fi

"$DUCKDB" -no-agent -readonly data/marts.duckdb -c "
    SELECT verdict, count(*) AS movies, round(avg(christmas_score)) AS avg_score
    FROM christmas_score GROUP BY verdict ORDER BY avg_score DESC;"
