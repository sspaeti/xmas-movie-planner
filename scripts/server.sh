#!/usr/bin/env bash
# The living-room server: DuckDB serving data/living_room.duckdb over the Quack protocol.
#   scripts/server.sh start | stop | status
# The server lives as long as its DuckDB session, so we keep stdin open with `tail -f`.
set -euo pipefail
DUCKDB="${DUCKDB:-.bin/duckdb}"
QUACK_URI="${QUACK_URI:-quack:localhost:9494}"
QUACK_TOKEN="${QUACK_TOKEN:-xmas-2026}"
PID=data/server.pid

running() { [ -f "$PID" ] && kill -0 "$(cat "$PID")" 2>/dev/null; }

case "${1:-status}" in
start)
    if running; then echo "quack server already running (pid $(cat "$PID"))"; exit 0; fi
    DUCKDB="$DUCKDB" QUACK_URI="$QUACK_URI" QUACK_TOKEN="$QUACK_TOKEN" setsid bash -c '
        tail -f /dev/null | "$DUCKDB" -no-agent data/living_room.duckdb \
            -cmd "CALL quack_serve('"'"'$QUACK_URI'"'"', token = '"'"'$QUACK_TOKEN'"'"');"
    ' > data/server.log 2>&1 &
    echo $! > "$PID"
    for _ in $(seq 50); do
        "$DUCKDB" -no-agent -c "FROM quack_query('$QUACK_URI', 'SELECT 1', token = '$QUACK_TOKEN')" > /dev/null 2>&1 && break
        sleep 0.1
    done
    running || { echo "quack server failed to start:"; cat data/server.log; exit 1; }
    echo "quack server up at $QUACK_URI (pid $(cat "$PID"), token $QUACK_TOKEN)"
    ;;
stop)
    if running; then kill -- "-$(cat "$PID")" 2>/dev/null || kill "$(cat "$PID")"; echo "quack server stopped"; fi
    rm -f "$PID"
    ;;
status)
    if running; then echo "quack server running (pid $(cat "$PID")) at $QUACK_URI"; else echo "quack server not running"; fi
    ;;
*) echo "usage: $0 start|stop|status"; exit 2 ;;
esac
