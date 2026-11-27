#!/usr/bin/env bash
# Fallback for step 7 when dbt is not installed: run the same dbt models with plain DuckDB.
# It renders the two Jinja calls the models use ({{ ref() }} and {{ var() }}) with sed and
# materializes staging models as views and marts as tables, in dependency order.
# This is NOT a dbt replacement (no tests, no lineage, no docs); it only keeps `make xmas`
# runnable everywhere. Install dbt v2 with `make xmas-install-dbt` for the real thing.
set -euo pipefail
DUCKDB="${DUCKDB:-.bin/duckdb}"
EXPORT_DIR="$(pwd)/data/export"
render() { sed -E "s/\{\{ *ref\('([a-z_]+)'\) *\}\}/\1/g; s|\{\{ *var\(\"export_dir\"\) *\}\}|$EXPORT_DIR|g" "$1"; }
{
    for m in stg_movies stg_pageviews; do
        echo "CREATE OR REPLACE VIEW $m AS"; render "dbt/models/staging/$m.sql"; echo ";"
    done
    for m in pageview_seasonality christmas_score; do
        echo "CREATE OR REPLACE TABLE $m AS"; render "dbt/models/marts/$m.sql"; echo ";"
    done
} | "$DUCKDB" -no-agent -bail data/marts.duckdb
echo "built 2 views and 2 tables in data/marts.duckdb with plain DuckDB (dbt not found)"
