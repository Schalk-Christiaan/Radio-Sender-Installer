#!/bin/bash
#
# Laat die ateljee-harbor se poort net toe vanaf STUDIO_HARBOR_ALLOW (en
# localhost); alle ander bronne word op daardie poort geweier. Eie ketting,
# so "start" kan veilig herhaal word en "stop" ruim alles op.

set -e

CONFIG_FILE="/opt/radio-orania/config/environment.conf"
CHAIN="RADIO_HARBOR"

clear_rules() {
    while iptables -D INPUT -j "$CHAIN" 2>/dev/null; do :; done
    iptables -F "$CHAIN" 2>/dev/null || true
    iptables -X "$CHAIN" 2>/dev/null || true
}

if [ "${1:-start}" = "stop" ]; then
    clear_rules
    exit 0
fi

# shellcheck source=/dev/null
source "$CONFIG_FILE"

clear_rules

[ -n "${STUDIO_HARBOR_PASSWORD:-}" ] || exit 0

port="${STUDIO_HARBOR_PORT:-8010}"

iptables -N "$CHAIN"
for src in 127.0.0.0/8 ${STUDIO_HARBOR_ALLOW:-}; do
    iptables -A "$CHAIN" -p tcp --dport "$port" -s "$src" -j RETURN
done
iptables -A "$CHAIN" -p tcp --dport "$port" -j DROP
iptables -I INPUT 1 -j "$CHAIN"
