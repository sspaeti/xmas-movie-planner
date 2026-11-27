#!/usr/bin/env bash
# Decide where step 1 reads the family's Google Sheet from. Prints one of:
#   pulled   data/sheet/*.csv exist (written by the gsheets extension, `make xmas-sheet-pull`)
#   export   the sheet is public and has the tabs: read it live over HTTPS as CSV
#   seed     fall back to seeds/*.csv (sheet empty, private or offline)
# Force one with SHEET=gsheets|pulled|export|seed.
set -uo pipefail
if [ -n "${SHEET:-}" ] && [ "${SHEET}" != auto ]; then echo "$SHEET"; exit 0; fi
if [ -s data/sheet/family.csv ] && [ -s data/sheet/watched.csv ]; then echo pulled; exit 0; fi
base="https://docs.google.com/spreadsheets/d/${SHEET_ID}/gviz/tq?tqx=out:csv"
# gviz silently returns the first tab when a tab name is unknown, so check the headers.
if curl -sfL -m 10 "$base&sheet=watched" 2>/dev/null | head -1 | grep -q tconst \
   && curl -sfL -m 10 "$base&sheet=family" 2>/dev/null | head -1 | grep -q max_minutes; then
    echo export
else
    echo seed
fi
