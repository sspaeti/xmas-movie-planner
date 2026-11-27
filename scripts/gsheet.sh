#!/usr/bin/env bash
# Read and write the family's Google Sheet with the DuckDB gsheets community extension.
#   scripts/gsheet.sh push   seeds/family.csv, seeds/watched.csv (+ out/schedule.csv) -> tabs family, watched, schedule
#   scripts/gsheet.sh pull   tabs family, watched -> data/sheet/*.csv (step 1 then reads those)
#
# Auth: by default the extension opens your browser for a Google login (OAuth).
# For unattended runs set GSHEET_KEY_FILE to a service-account JSON key and share the sheet with it.
#
# The gsheets extension had no build for DuckDB 2.0 when this was written (Nov 2026), so this
# script uses a DuckDB 1.5 binary for the sheet work and falls forward to 2.0 once a build exists.
set -euo pipefail
: "${SHEET_ID:?SHEET_ID is not set}"
DUCKDB="${DUCKDB:-.bin/duckdb}"
OLD_VERSION=1.5.6

pick_duckdb() {
    if "$DUCKDB" -c "INSTALL gsheets FROM community; LOAD gsheets;" > /dev/null 2>&1; then echo "$DUCKDB"; return; fi
    if command -v duckdb > /dev/null && duckdb --version | grep -q '^v1\.5'; then echo duckdb; return; fi
    local bin=".bin/duckdb-$OLD_VERSION"
    if [ ! -x "$bin" ]; then
        case "$(uname -s)-$(uname -m)" in
            Linux-x86_64)  asset=duckdb_cli-linux-amd64.zip ;;
            Linux-aarch64) asset=duckdb_cli-linux-arm64.zip ;;
            Darwin-*)      asset=duckdb_cli-osx-universal.zip ;;
            *) echo "unsupported platform" >&2; exit 1 ;;
        esac
        echo "downloading DuckDB $OLD_VERSION for the gsheets extension..." >&2
        curl -fsSL -o .bin/old.zip "https://github.com/duckdb/duckdb/releases/download/v$OLD_VERSION/$asset"
        unzip -qo .bin/old.zip -d .bin/old && mv .bin/old/duckdb "$bin" && rm -rf .bin/old .bin/old.zip
    fi
    echo "$bin"
}
G="$(pick_duckdb)"
if [ -n "${GSHEET_KEY_FILE:-}" ]; then
    SECRET="CREATE SECRET (TYPE gsheet, PROVIDER key_file, FILEPATH '$GSHEET_KEY_FILE');"
else
    SECRET="CREATE SECRET (TYPE gsheet);"   # opens the browser
fi

case "${1:-}" in
push)
    SCHEDULE=""
    [ -s out/schedule.csv ] && SCHEDULE="COPY (FROM read_csv('out/schedule.csv')) TO '$SHEET_ID' (FORMAT gsheet, sheet 'schedule', create_if_not_exists true);"
    "$G" -bail -c "
        INSTALL gsheets FROM community; LOAD gsheets; $SECRET
        COPY (FROM read_csv('seeds/family.csv'))  TO '$SHEET_ID' (FORMAT gsheet, sheet 'family',  create_if_not_exists true);
        COPY (FROM read_csv('seeds/watched.csv')) TO '$SHEET_ID' (FORMAT gsheet, sheet 'watched', create_if_not_exists true);
        $SCHEDULE"
    echo "pushed to https://docs.google.com/spreadsheets/d/$SHEET_ID"
    ;;
pull)
    mkdir -p data/sheet
    "$G" -bail -c "
        INSTALL gsheets FROM community; LOAD gsheets; $SECRET
        COPY (FROM read_gsheet('$SHEET_ID', sheet = 'family'))  TO 'data/sheet/family.csv'  (HEADER);
        COPY (FROM read_gsheet('$SHEET_ID', sheet = 'watched')) TO 'data/sheet/watched.csv' (HEADER);"
    echo "pulled tabs family and watched into data/sheet/"
    ;;
*) echo "usage: $0 push|pull"; exit 2 ;;
esac
