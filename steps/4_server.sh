#!/usr/bin/env bash
# Step 4: SERVER
# DuckDB 2.0 speaks the Quack protocol: one DuckDB serves, many DuckDBs connect.
# The laptop in the living room serves data/living_room.duckdb. The whole family votes
# at the same time, each from their own DuckDB client. The triggers from step 3
# run on the server, so the leaderboard is always right, whoever writes.
set -euo pipefail
DUCKDB="${DUCKDB:-.venv/bin/duckdb}"
QUACK_URI="${QUACK_URI:-quack:localhost:9494}"
QUACK_TOKEN="${QUACK_TOKEN:-xmas-2026}"

scripts/server.sh start

# Who is voting? Ask the server (a stateless one-off query).
voters=$("$DUCKDB" -no-agent -noheader -list -c "
    FROM quack_query('$QUACK_URI', 'SELECT name FROM voters ORDER BY name', token = '$QUACK_TOKEN');")

# Each voter is a separate DuckDB process that casts five votes in one statement.
vote() {
    # DuckDB uses optimistic concurrency: if two voters make the trigger update the same
    # leaderboard row in the same instant, one gets "Conflict on update" and simply retries.
    for attempt in 1 2 3 4 5 6 7 8 9 10; do
        if "$DUCKDB" -no-agent -bail -c "
            ATTACH '$QUACK_URI' AS living_room (TOKEN '$QUACK_TOKEN');
            INSERT INTO living_room.votes (voter, tconst, stars)
                SELECT '$1', tconst, 3 + (hash(tconst || '$1') % 3)::INT
                FROM living_room.candidates
                ORDER BY hash(tconst || '$1') LIMIT 5;" > "data/vote_$1.log" 2>&1; then
            [ "$attempt" -gt 1 ] && echo "  $1 voted (after $((attempt - 1)) write conflict(s), retried)"
            return 0
        fi
        sleep "0.$((RANDOM % 9 + 1))"
    done
    echo "  $1: vote failed, see data/vote_$1.log"
}
echo "$(echo "$voters" | wc -l) voters, each with their own DuckDB client, all at once..."
for name in $voters; do vote "$name" & done
wait

# One more client reads the result. CONNECT routes the whole session to the server.
"$DUCKDB" -no-agent -c "
    ATTACH '$QUACK_URI' AS living_room (TOKEN '$QUACK_TOKEN');
    CONNECT living_room;
    SELECT count(*) AS votes, count(DISTINCT voter) AS voters FROM votes;
    SELECT title, votes, stars, bar(stars, 0, max(stars) OVER (), 25) AS chart
    FROM leaderboard ORDER BY stars DESC, votes DESC LIMIT 8;
    SELECT voter, count(*) AS log_entries, count(note) AS notes FROM vote_audit GROUP BY voter ORDER BY voter;"
echo "server keeps running for step 5 (the browser). Stop it with: make xmas-stop"
