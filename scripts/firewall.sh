#!/usr/bin/env bash
# Let phones on the home network reach the Movie Picker through ufw, and nothing else.
#   scripts/firewall.sh check | open | close
# Opens only the page port and the Quack port, only for the local subnet (e.g. 192.168.1.0/24).
# `open` and `close` need sudo; `check` reads ufw's rule file and needs no rights.
set -euo pipefail
WEB_PORT="${WEB_PORT:-8000}"
QUACK_PORT="${QUACK_PORT:-9494}"
RULES=/etc/ufw/user.rules

ufw_active() { grep -qs '^ENABLED=yes' /etc/ufw/ufw.conf; }
port_open() { grep -qsE "^### tuple ### allow tcp $1 " "$RULES"; }

# The subnet of the interface that has the LAN address, e.g. 192.168.1.0/24.
subnet() {
    local ip
    ip=$( (ip -4 route get 1.1.1.1 2>/dev/null || true) | awk '{for (i = 1; i < NF; i++) if ($i == "src") print $(i + 1)}')
    (ip -4 route show 2>/dev/null || true) | awk -v ip="$ip" '$0 ~ ("src " ip "( |$)") && /scope link/ {print $1; exit}'
}

case "${1:-check}" in
check)
    ufw_active || exit 0
    if [ ! -r "$RULES" ]; then
        echo
        echo "ℹ  ufw is active ($RULES is not readable without sudo). If phones only see a loading page,"
        echo "   open ports $WEB_PORT and $QUACK_PORT for your home network:  make xmas-firewall-open"
        echo "   Close them again after the holidays:                         make xmas-firewall-close"
    elif ! port_open "$WEB_PORT" || ! port_open "$QUACK_PORT"; then
        echo
        echo "⚠  The ufw firewall blocks phones from reaching ports $WEB_PORT and $QUACK_PORT."
        echo "   Open them for your home network only:  make xmas-firewall-open"
        echo "   Close them again after the holidays:   make xmas-firewall-close"
    fi
    ;;
open)
    net=$(subnet); [ -n "$net" ] || { echo "could not find the local subnet"; exit 1; }
    for port in "$WEB_PORT" "$QUACK_PORT"; do
        sudo ufw allow from "$net" to any port "$port" proto tcp comment 'xmas-movie-planner'
    done
    echo "opened ports $WEB_PORT and $QUACK_PORT for $net"
    ;;
close)
    net=$(subnet); [ -n "$net" ] || { echo "could not find the local subnet"; exit 1; }
    for port in "$WEB_PORT" "$QUACK_PORT"; do
        sudo ufw delete allow from "$net" to any port "$port" proto tcp || true
    done
    echo "closed ports $WEB_PORT and $QUACK_PORT"
    ;;
esac
