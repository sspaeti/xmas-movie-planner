#!/usr/bin/env bash
# The living-room server: DuckDB serving data/living_room.duckdb over the Quack protocol.
#   scripts/server.sh start | stop | status
# The server lives as long as its DuckDB session, so we keep stdin open with `tail -f`.
set -euo pipefail
DUCKDB="${DUCKDB:-.venv/bin/duckdb}"
QUACK_URI="${QUACK_URI:-quack:localhost:9494}"
QUACK_TOKEN="${QUACK_TOKEN:-xmas-2026}"
PID=data/server.pid

# LAN=1 lets other devices on the network connect (phones, tablets): listen on all interfaces
# over plain HTTP. Fine at home, never on the open internet (see README "Share it with the family").
SERVE_ARGS="'$QUACK_URI', token = '$QUACK_TOKEN'"
if [ "${LAN:-0}" = 1 ]; then
    SERVE_ARGS="'quack:0.0.0.0:${QUACK_URI##*:}', token = '$QUACK_TOKEN', allow_other_hostname = true, disable_ssl = true"
fi
export SERVE_ARGS

running() { [ -f "$PID" ] && kill -0 "$(cat "$PID")" 2>/dev/null; }

case "${1:-status}" in
start)
    if running; then echo "quack server already running (pid $(cat "$PID"))"; exit 0; fi
    # A Quack server exposes full SQL to anyone with the token. So right after it starts, the session
    # gives up file and network access and locks its configuration: clients can only touch
    # the tables in living_room.duckdb.
    DUCKDB="$DUCKDB" setsid bash -c '
        tail -f /dev/null | "$DUCKDB" -no-agent data/living_room.duckdb \
            -cmd "CALL quack_serve($SERVE_ARGS);" \
            -cmd "SET enable_external_access = false;" \
            -cmd "SET lock_configuration = true;"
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
