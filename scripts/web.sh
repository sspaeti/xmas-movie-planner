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
        BIND=127.0.0.1; [ "${LAN:-0}" = 1 ] && BIND=0.0.0.0
        python3 -m http.server "$WEB_PORT" --bind "$BIND" -d web > data/web.log 2>&1 &
        echo $! > "$PID"; sleep 0.5
    fi
    echo "Movie Picker: http://localhost:$WEB_PORT"
    if [ "${LAN:-0}" = 1 ]; then
        ip=$( (ip -4 route get 1.1.1.1 2>/dev/null || true) | awk '{for (i = 1; i < NF; i++) if ($i == "src") print $(i + 1)}')
        [ -n "$ip" ] || ip=$( (hostname -I 2>/dev/null || true) | awk '{print $1}')
        ip=${LAN_HOST:-${ip:-<this-machine-ip>}}
        link="http://$ip:$WEB_PORT/?token=${QUACK_TOKEN:-xmas-2026}"
        echo "For the family: $link"
        # One link per person, with the name already selected (&person=...). Names come from the server.
        names=$("${DUCKDB:-.venv/bin/duckdb}" -no-agent -noheader -list -c "
            FROM quack_query('${QUACK_URI:-quack:localhost:9494}', 'SELECT name FROM voters ORDER BY name',
                             token = '${QUACK_TOKEN:-xmas-2026}');" 2>/dev/null || true)
        while IFS= read -r name; do
            [ -n "$name" ] || continue
            printf '  %-8s %s&person=%s\n' "$name" "$link" "$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]')"
        done <<< "$names"
        scripts/firewall.sh check
    fi
    ;;
stop)
    if running; then kill "$(cat "$PID")"; echo "web server stopped"; fi
    rm -f "$PID"
    ;;
esac
