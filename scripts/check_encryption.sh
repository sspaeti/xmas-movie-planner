#!/usr/bin/env bash
# Step 6, the proof: without the key the file is noise.
set -uo pipefail
DUCKDB="${DUCKDB:-.venv/bin/duckdb}"
F=data/family_private.duckdb
echo "1) open without a key:"
"$DUCKDB" -no-agent -readonly "$F" -c "FROM profiles" 2>&1 | head -1 | sed 's/^/   /'
echo "2) open with a wrong key:"
"$DUCKDB" -no-agent -c "ATTACH '$F' AS private (ENCRYPTION_KEY 'bah-humbug', READ_ONLY); FROM private.profiles" 2>&1 | head -1 | sed 's/^/   /'
echo "3) search the raw bytes for a kid's name:"
kid=$(awk -F, '$2=="kid"{print $1; exit}' seeds/family.csv)
echo "   grep -c '$kid' $F                -> $(grep -a -c "$kid" "$F") matches (encrypted)"
echo "   grep -c '$kid' seeds/family.csv  -> $(grep -c "$kid" seeds/family.csv) match (plaintext CSV, for comparison)"
