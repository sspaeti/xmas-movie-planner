#!/usr/bin/env bash
# Clear all votes on the living room server, so the family starts from zero.
# Steps 3 and 4 cast demo votes (to show the triggers and concurrent writers); this removes them.
# The candidates, the voters and the four triggers stay.
set -euo pipefail
DUCKDB="${DUCKDB:-.venv/bin/duckdb}"
QUACK_URI="${QUACK_URI:-quack:localhost:9494}"
QUACK_TOKEN="${QUACK_TOKEN:-xmas-2026}"

"$DUCKDB" -no-agent -bail -c "
    ATTACH '$QUACK_URI' AS living_room (TOKEN '$QUACK_TOKEN');
    DELETE FROM living_room.vote_audit;
    DELETE FROM living_room.leaderboard;
    DELETE FROM living_room.votes;" > /dev/null
echo "votes cleared: the family starts from zero"
