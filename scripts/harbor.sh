#!/bin/bash

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "$SCRIPT_DIR/progress.sh"
source "$SCRIPT_DIR/../config/environment.conf"

UNIT=/etc/systemd/system/radio-harbor-firewall.service

progress 10 "Kontroleer ateljee-harbor"

if [ -z "${STUDIO_HARBOR_PASSWORD:-}" ]; then

    if [ -f "$UNIT" ]; then
        systemctl disable --now radio-harbor-firewall.service >/dev/null 2>&1 || true
        rm -f "$UNIT"
        systemctl daemon-reload
    fi

    progress 100 "Geen ateljee-harbor ingestel"
    exit 0

fi

progress 50 "Installeer harbor-firewall"

mkdir -p /opt/radio-orania/network

install -m 755 "$SCRIPT_DIR/../templates/harbor-firewall.sh" /opt/radio-orania/network/harbor-firewall.sh
install -m 644 "$SCRIPT_DIR/../templates/radio-harbor-firewall.service" "$UNIT"

systemctl daemon-reload
systemctl enable radio-harbor-firewall.service >/dev/null 2>&1
systemctl restart radio-harbor-firewall.service

progress 100 "Klaar"
