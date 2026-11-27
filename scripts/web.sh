#!/usr/bin/env bash
# Static file server for the Movie Picker page (web/index.html). No backend logic here:
# the page runs DuckDB-Wasm and talks to the Quack server directly.
#   scripts/web.sh start | stop
set -euo pipefail
WEB_PORT="${WEB_PORT:-8000}"
PID=data/web.pid
running() { [ -f "$PID" ] && kill -0 "$(cat "$PID")" 2>/dev/null; }
case "${1:-start}" in
start)
    if ! running; then
        python3 -m http.server "$WEB_PORT" --bind 127.0.0.1 -d web > data/web.log 2>&1 &
        echo $! > "$PID"; sleep 0.5
    fi
    echo "Movie Picker: http://localhost:$WEB_PORT"
    ;;
stop)
    if running; then kill "$(cat "$PID")"; echo "web server stopped"; fi
    rm -f "$PID"
    ;;
esac
