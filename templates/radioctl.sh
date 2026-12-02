#!/bin/bash

set -euo pipefail

BASE_DIR="/opt/radio-orania"
CONFIG_FILE="$BASE_DIR/config/environment.conf"
INSTALLER_DIR="$BASE_DIR/installer"
SOCKET_FILE="$BASE_DIR/liquidsoap/socket"

contains_shell_metachars() {
    case "$1" in
        *[\"\'\`\;\\\$]*) return 0 ;;
    esac
    return 1
}

is_valid_plain_text() {
    [ -n "$1" ] && ! contains_shell_metachars "$1"
}

is_valid_url() {
    [ -n "$1" ] || return 1
    [[ "$1" =~ ^https?:// ]] || return 1
    contains_shell_metachars "$1" && return 1
    case "$1" in
        *[[:space:]]*) return 1 ;;
    esac
    return 0
}

need_root() {
    if [ "$EUID" -ne 0 ]; then
        echo "Hierdie opdrag moet as root loop. Gebruik: sudo radioctl $1"
        exit 1
    fi
}

load_config() {
    if [ -f "$CONFIG_FILE" ]; then
        # shellcheck disable=SC1090
        source "$CONFIG_FILE"
    fi
}

# radio_uptime - "3h 12m" vir radio-orania.service, leeg as dit nie loop nie.
radio_uptime() {
    systemctl is-active --quiet radio-orania.service 2>/dev/null || return 0
    local started started_ts elapsed
    started=$(systemctl show radio-orania.service -p ActiveEnterTimestamp --value 2>/dev/null)
    [ -n "$started" ] && [ "$started" != "n/a" ] || return 0
    started_ts=$(date -d "$started" +%s 2>/dev/null) || return 0
    elapsed=$(( $(date +%s) - started_ts ))
    echo "$(( elapsed / 3600 ))h $(( (elapsed % 3600) / 60 ))m"
}

RADIO_SERVICES="radio-orania.service filebrowser.service radio-notify.service radio-orania-restart.timer radio-network-watchdog.service"

# cmd_status_kv - masjienleesbare status (sleutel=waarde) vir die
# beheerpaneel-skerm, sodat dit nie die mens-teks hoef te ontleed nie.
# Die netwerk-/modemreëls kom reguit uit die watchdog se statuslêer.
cmd_status_kv() {
    load_config
    local up=0 total=0 svc
    for svc in $RADIO_SERVICES; do
        [ -f "/etc/systemd/system/$svc" ] || continue
        total=$((total + 1))
        if systemctl is-active --quiet "$svc" 2>/dev/null; then
            up=$((up + 1))
        else
            echo "down=$svc"
        fi
    done
    echo "station=${STATION_NAME:-}"
    echo "stream_url=${STREAM_URL:-}"
    echo "source=$(cat "$BASE_DIR/liquidsoap/active_source" 2>/dev/null)"
    echo "override=$(cat "$BASE_DIR/liquidsoap/source_override" 2>/dev/null)"
    echo "uptime=$(radio_uptime)"
    echo "services_up=$up"
    echo "services_total=$total"
    echo "disk_free=$(df -h "$BASE_DIR" 2>/dev/null | awk 'NR==2 {print $4}')"
    cat "$BASE_DIR/network/status" 2>/dev/null
}

# cmd_modem - wat die watchdog laas uit die modem gelees het.
cmd_modem() {
    local f="$BASE_DIR/network/status"
    if ! grep -q '^modem_' "$f" 2>/dev/null; then
        echo "Modem         : geen data nie (nie ingeprop nie, of watchdog loop nie)"
        return 0
    fi
    local sim net prov bars rsrp num mb ok
    sim=$(sed -n 's/^modem_sim=//p' "$f");      net=$(sed -n 's/^modem_net=//p' "$f")
    prov=$(sed -n 's/^modem_provider=//p' "$f"); bars=$(sed -n 's/^modem_bars=//p' "$f")
    rsrp=$(sed -n 's/^modem_rsrp=//p' "$f");    num=$(sed -n 's/^modem_number=//p' "$f")
    mb=$(sed -n 's/^modem_month_mb=//p' "$f")
    ok=$(sed -n 's/^backup_ok=//p' "$f")
    case "$sim" in
        ok)   sim="ok" ;;
        geen) sim="NIE GEVIND NIE (kyk of die SIM ingesit is)" ;;
        pin)  sim="wag vir PIN" ;;
    esac
    echo "Modem SIM     : $sim"
    echo "Netwerk       : ${prov:-?} ${net:-?}"
    echo "Sein          : ${bars:-?}/5 balkies${rsrp:+, RSRP $rsrp dBm}"
    echo "Nommer        : ${num:-onbekend}"
    echo "Data dié maand: ${mb:-0} MB"
    [ -n "$ok" ] && echo "Rugsteunlyn   : $( [ "$ok" = ja ] && echo werk || echo 'werk NIE')"
}

cmd_status() {
    load_config

    local force="${1:-}"

    local green="" red="" bold="" reset=""
    if [ -t 1 ] || [ "$force" = "--color" ]; then
        green=$'\033[32m'
        red=$'\033[31m'
        bold=$'\033[1m'
        reset=$'\033[0m'
    fi

    echo "${bold}Sender Naam${reset}   : ${STATION_NAME:-onbekend}"
    echo "${bold}Stroom URL${reset}    : ${STREAM_URL:-onbekend}"

    local volume_str="onbekend"
    if command -v amixer >/dev/null 2>&1; then
        local card sget_out raw
        card=$(alsa_card_for_device "${ALSA_DEVICE:-default}")

        if [ -n "${AUDIO_PORT:-}" ]; then
            sget_out=$(amixer -c "$card" sget "$AUDIO_PORT" 2>/dev/null)
        fi
        [ -z "${sget_out:-}" ] && sget_out=$(amixer -c "$card" sget Master 2>/dev/null)
        [ -z "${sget_out:-}" ] && sget_out=$(amixer -c "$card" sget PCM 2>/dev/null)

        raw=$(echo "${sget_out:-}" | sed -n 's/.*\[\([0-9]\+\)%\].*/\1/p' | head -1)
        if [ -n "$raw" ]; then
            volume_str="${raw}%${AUDIO_PORT:+ ($AUDIO_PORT)}"
        fi
    fi
    echo "${bold}Volume${reset}        : ${volume_str}"

    if [ -f "$BASE_DIR/network/active_network" ]; then
        echo "${bold}Netwerk${reset}       : $(cat "$BASE_DIR/network/active_network" 2>/dev/null || echo onbekend)"
    fi

    local active_label="onbekend" active_url=""
    if [ -f "$BASE_DIR/liquidsoap/active_source" ]; then
        case "$(cat "$BASE_DIR/liquidsoap/active_source" 2>/dev/null)" in
            ateljee)   active_label="Ateljee (direk)" ;;
            primer)    active_label="Hoofstroom";       active_url="${STREAM_URL:-}" ;;
            rugsteun)  active_label="Rugsteun-stroom";  active_url="${BACKUP_STREAM_URL:-}" ;;
            noodmusiek) active_label="Noodmusiek (plaaslik)" ;;
        esac
    fi
    if [ -n "$active_url" ]; then
        echo "${bold}Aktiewe Bron${reset}  : ${active_label} (${active_url})"
    else
        echo "${bold}Aktiewe Bron${reset}  : ${active_label}"
    fi

    local uptime_str
    uptime_str=$(radio_uptime)
    echo "${bold}Aanlyn${reset}        : ${uptime_str:-nie aktief nie}"

    echo

    for svc in $RADIO_SERVICES; do
        if [ -f "/etc/systemd/system/$svc" ]; then
            if systemctl is-active --quiet "$svc" 2>/dev/null; then
                printf "%-28s %s\n" "$svc" "${green}loop${reset}"
            else
                printf "%-28s %s\n" "$svc" "${red}loop nie${reset}"
            fi
        fi
    done

    echo
    df -h "$BASE_DIR" 2>/dev/null | awk 'NR==2 {print "Beskikbare skyfspasie: " $4}'
}

cmd_monitor_url() {
    load_config

    if [ "${INSTALL_DASHBOARD:-no}" != "yes" ]; then
        echo "Monitor-aftakking is nie geaktiveer nie."
        exit 1
    fi

    local ip
    ip=$(hostname -I 2>/dev/null | awk '{print $1}')
    ip=${ip:-localhost}

    echo "http://${ip}:${ICECAST_PORT}/monitor"
}

cmd_dash() {
    if [ ! -x /usr/local/bin/radio-dash ]; then
        echo "Beheerpaneel-skerm is nie geïnstalleer nie."
        exit 1
    fi

    exec /usr/local/bin/radio-dash
}

cmd_start()   { need_root "start";   systemctl start radio-orania.service; }
cmd_stop()    { need_root "stop";    systemctl stop radio-orania.service; }
cmd_restart() { need_root "restart"; systemctl restart radio-orania.service; }

cmd_logs() {
    if [ "${1:-}" = "-f" ]; then
        journalctl -u radio-orania -f
    else
        journalctl -u radio-orania -n 100 --no-pager
    fi
}

cmd_test_stream() {
    load_config

    if [ -z "${STREAM_URL:-}" ]; then
        echo "Geen stroom URL in konfigurasie gevind nie."
        exit 1
    fi

    echo "Toets: $STREAM_URL"

    if curl -Is --max-time 10 "$STREAM_URL" >/dev/null 2>&1; then
        echo "Stroom is bereikbaar."
    else
        echo "Stroom antwoord nie."
        exit 1
    fi
}

cmd_media() {
    if [ -f "$BASE_DIR/filebrowser/credentials.txt" ]; then
        cat "$BASE_DIR/filebrowser/credentials.txt"
    else
        echo "File Browser is nie geïnstalleer nie, of credentials.txt ontbreek."
    fi
}

cmd_backup() {
    need_root "backup"

    mkdir -p "$BASE_DIR/backups"

    local dest
    dest="$BASE_DIR/backups/media-$(date +%Y%m%d-%H%M%S).tar.gz"

    tar -czf "$dest" -C "$BASE_DIR" media

    echo "Rugsteun gestoor: $dest"
}

cmd_bufferstat() {
    if ! command -v socat >/dev/null 2>&1; then
        echo "Netwerk-buffer   : onbekend (socat nie geïnstalleer nie)"
        return
    fi

    if [ ! -S "$SOCKET_FILE" ]; then
        echo "Netwerk-buffer   : onbekend (radio loop nie, of nie geaktiveer nie)"
        return
    fi

    local ns=""
    if [ -f "$BASE_DIR/liquidsoap/active_source" ]; then
        case "$(cat "$BASE_DIR/liquidsoap/active_source" 2>/dev/null)" in
            ateljee)   ns="studio_input" ;;
            primer)    ns="radio_input" ;;
            rugsteun)  ns="backup_input" ;;
        esac
    fi

    if [ -z "$ns" ]; then
        echo "Netwerk-buffer   : n.v.t. (noodmusiek is op-lug)"
        return
    fi

    # "quit" ná die opdrag laat Liquidsoap self die koppeling toemaak sodra
    # dit geantwoord het; "timeout" is 'n bykomende slot-wagter sodat 'n
    # onverwagte hang nooit die dashboard se herteken-lus kan blokkeer nie.
    local resp
    resp=$(printf '%s\nquit\n' "${ns}.buffer_length" \
        | timeout 2 socat - "UNIX-CONNECT:${SOCKET_FILE}" 2>/dev/null \
        | sed -n '1p') || true

    if [[ "$resp" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
        printf 'Netwerk-buffer   : %.1fs\n' "$resp"
    else
        echo "Netwerk-buffer   : onbekend"
    fi
}

cmd_datausage() {
    if ! command -v vnstat >/dev/null 2>&1; then
        echo "Data verbruik    : onbekend (vnstat nie geïnstalleer nie)"
        return
    fi

    local iface line today month
    iface=$(ip route show default 2>/dev/null | awk '{print $5; exit}') || true

    if [ -n "$iface" ]; then
        line=$(timeout 3 vnstat --oneline -i "$iface" 2>/dev/null) || true
    else
        line=$(timeout 3 vnstat --oneline 2>/dev/null) || true
    fi

    if [ -z "$line" ]; then
        echo "Data verbruik    : onbekend"
        return
    fi

    # --oneline se veldvolgorde (vnstat-dokumentasie): 6=totaal vandag,
    # 11=totaal hierdie maand.
    today=$(printf '%s' "$line" | awk -F';' '{print $6}') || true
    month=$(printf '%s' "$line" | awk -F';' '{print $11}') || true

    echo "Data verbruik    : Vandag ${today:-onbekend}   Maand ${month:-onbekend}"
}

cmd_sysstats() {
    local load
    load=$(awk '{print $1, $2, $3}' /proc/loadavg 2>/dev/null) || true
    echo "CPU-las (1/5/15m): ${load:-onbekend}"

    if command -v free >/dev/null 2>&1; then
        free -h | awk '/^Mem:/ {print "Geheue           : " $3 " / " $2 " in gebruik"}'
    else
        echo "Geheue           : onbekend"
    fi

    df -h "$BASE_DIR" 2>/dev/null | awk 'NR==2 {print "Skyfspasie       : " $3 " / " $2 " in gebruik (" $4 " beskikbaar)"}'

    if [ -f /sys/class/thermal/thermal_zone0/temp ]; then
        local temp_raw temp_c
        temp_raw=$(cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null) || true
        temp_c=$(awk -v t="${temp_raw:-}" 'BEGIN { if (t != "") printf "%.1f", t / 1000 }') || true
        echo "CPU-temperatuur  : ${temp_c:-onbekend}°C"
    else
        echo "CPU-temperatuur  : onbekend"
    fi
}

# --- BEHEER-oortjie: handmatige bron-wissel -----------------------------
#
# Skryf net 'n woord na radio.liq se source_override-lêer - Liquidsoap
# lees dit self elke 2 sekondes (sien radio.liq), geen socat/socket nodig
# nie. Die wissel is doelbewus TYDELIK: radio.liq stel dit terug na
# "outomaties" by elke diens-begin (sien radio.liq se opmerking daaroor),
# so 'n vergete wissel bly nie oor 'n herbegin/herlaai heen vassit nie.
cmd_wissel() {
    need_root "wissel <1|2|musiek|outomaties>"
    load_config

    local choice="$1" val label

    case "$choice" in
        1)
            val="primer"
            label="Bron 1"
            ;;
        2)
            if [ -z "${BACKUP_STREAM_URL:-}" ]; then
                echo "Geen rugsteun-stroom ingestel nie."
                exit 1
            fi
            val="rugsteun"
            label="Bron 2"
            ;;
        musiek)
            val="noodmusiek"
            label="Musiek"
            ;;
        outomaties|"")
            val=""
            label="Outomaties"
            ;;
        *)
            echo "Gebruik: radioctl wissel <1|2|musiek|outomaties>"
            exit 1
            ;;
    esac

    local override_file="$BASE_DIR/liquidsoap/source_override"
    local tmp
    tmp=$(mktemp)
    printf '%s' "$val" > "$tmp"
    install -m 644 -o radio-orania -g audio "$tmp" "$override_file"
    rm -f "$tmp"

    echo "Bron gewissel na: $label"
}

# --- TOETS-oortjie: foutsimulasie vir die dashboard ---------------------
#
# Elke toets is doelbewus SELFSTANDIG omkeerbaar (of outomaties, of via 'n
# eksplisiete "restore"-opdrag), en raak nooit meer as wat nodig is nie -
# sien docs/adr/0001-dashboard-single-screen-tab-navigation.md vir die
# volledige besluit-geskiedenis hieroor.

TEST_INTERNET_MARKER="$BASE_DIR/liquidsoap/.test_internet_blocked"
TEST_INTERNET_REVERT_SECS=60
TEST_INTERNET_REVERT_UNIT="radio-orania-test-internet-revert"

test_source_id() {
    case "$1" in
        1) echo "radio_input" ;;
        2) echo "backup_input" ;;
        *) return 1 ;;
    esac
}

test_source_marker() {
    echo "$BASE_DIR/liquidsoap/.test_bron${1}_stopped"
}

cmd_test_source_status() {
    local n="$1" marker
    marker=$(test_source_marker "$n") || { echo "onbekend"; exit 1; }

    if [ -f "$marker" ]; then
        echo "gestop"
    else
        echo "loop"
    fi
}

cmd_test_source_stop() {
    need_root "test-source-stop <1|2>"
    load_config

    local n="$1" id marker
    id=$(test_source_id "$n") || { echo "Ongeldige bron: $n"; exit 1; }

    if [ "$n" = "2" ] && [ -z "${BACKUP_STREAM_URL:-}" ]; then
        echo "Geen rugsteun-stroom ingestel nie."
        exit 1
    fi

    if command -v socat >/dev/null 2>&1 && [ -S "$SOCKET_FILE" ]; then
        printf '%s\nquit\n' "${id}.stop" \
            | timeout 2 socat - "UNIX-CONNECT:${SOCKET_FILE}" >/dev/null 2>&1 || true
    fi

    marker=$(test_source_marker "$n")
    touch "$marker"

    echo "Bron $n se wegval gesimuleer."
}

cmd_test_source_start() {
    need_root "test-source-start <1|2>"

    local n="$1" id marker
    id=$(test_source_id "$n") || { echo "Ongeldige bron: $n"; exit 1; }

    if command -v socat >/dev/null 2>&1 && [ -S "$SOCKET_FILE" ]; then
        printf '%s\nquit\n' "${id}.start" \
            | timeout 2 socat - "UNIX-CONNECT:${SOCKET_FILE}" >/dev/null 2>&1 || true
    fi

    marker=$(test_source_marker "$n")
    rm -f "$marker"

    echo "Bron $n herstel."
}

cmd_test_internet_status() {
    if [ -f "$TEST_INTERNET_MARKER" ]; then
        echo "geblokkeer"
    else
        echo "normaal"
    fi
}

cmd_test_internet_block() {
    need_root "test-internet-block"

    if ! command -v iptables >/dev/null 2>&1; then
        echo "iptables nie geïnstalleer nie."
        exit 1
    fi

    if [ -f "$TEST_INTERNET_MARKER" ]; then
        echo "Internet-blokkade is klaar aktief."
        exit 0
    fi

    # Reeds-gevestigde koppelinge (soos 'n bestaande SSH-sessie) bly
    # toegelaat - net NUWE uitgaande koppelinge word geblokkeer. Albei
    # reëls dra 'n unieke comment-etiket sodat restore() net ONS reëls
    # verwyder, nooit enige reeds-bestaande firewall-reël nie.
    iptables -I OUTPUT 1 \
        -m state --state ESTABLISHED,RELATED \
        -m comment --comment radio-orania-test-established \
        -j ACCEPT
    iptables -A OUTPUT \
        -m comment --comment radio-orania-test \
        -j DROP

    touch "$TEST_INTERNET_MARKER"

    if command -v systemd-run >/dev/null 2>&1; then
        systemd-run --unit="$TEST_INTERNET_REVERT_UNIT" \
            --on-active="$TEST_INTERNET_REVERT_SECS" \
            /usr/local/bin/radioctl test-internet-restore >/dev/null 2>&1 || true
    fi

    echo "Internet geblokkeer (herstel outomaties na ${TEST_INTERNET_REVERT_SECS}s, of kies hierdie opsie weer)."
}

cmd_test_internet_restore() {
    need_root "test-internet-restore"

    if command -v iptables >/dev/null 2>&1; then
        while iptables -C OUTPUT -m comment --comment radio-orania-test -j DROP 2>/dev/null; do
            iptables -D OUTPUT -m comment --comment radio-orania-test -j DROP
        done
        while iptables -C OUTPUT -m state --state ESTABLISHED,RELATED -m comment --comment radio-orania-test-established -j ACCEPT 2>/dev/null; do
            iptables -D OUTPUT -m state --state ESTABLISHED,RELATED -m comment --comment radio-orania-test-established -j ACCEPT
        done
    fi

    rm -f "$TEST_INTERNET_MARKER"

    systemctl stop "${TEST_INTERNET_REVERT_UNIT}.service" >/dev/null 2>&1 || true

    echo "Internet herstel."
}

cmd_test_service_crash() {
    need_root "test-service-crash"

    systemctl kill --signal=SIGKILL radio-orania.service

    echo "Diens doodgemaak - wag ~5s vir outo-herstel (Restart=always)."
}

cmd_test_notify() {
    load_config

    if [ -z "${NTFY_URL:-}" ]; then
        echo "Kennisgewing-toets: geen NTFY_URL ingestel nie."
        exit 1
    fi

    local args=(-fsS --max-time 10 -o /dev/null
        -H "Title: ${STATION_NAME:-Radio Orania}"
        -H "Tags: test_tube"
        -d "Toets-kennisgewing vanaf die sender.")
    [ -n "${NTFY_TOKEN:-}" ] && args+=(-H "Authorization: Bearer $NTFY_TOKEN")

    if curl "${args[@]}" "$NTFY_URL"; then
        echo "Kennisgewing-toets: gestuur."
    else
        echo "Kennisgewing-toets: misluk."
        exit 1
    fi
}

cmd_test_soundcard() {
    need_root "test-soundcard"
    load_config

    if ! command -v speaker-test >/dev/null 2>&1; then
        echo "Klankkaart-toets: onbekend (speaker-test nie geïnstalleer nie)."
        exit 1
    fi

    if timeout 3 speaker-test -D "${ALSA_DEVICE:-default}" -c 2 -t sine -f 1000 -l 1 >/dev/null 2>&1; then
        echo "Klankkaart-toets: geslaag (${ALSA_DEVICE:-default})."
    else
        echo "Klankkaart-toets: misluk (${ALSA_DEVICE:-default} dalk in gebruik deur die radio-diens, of nie bereikbaar nie)."
        exit 1
    fi
}

alsa_card_for_device() {
    local device="${1:-default}"
    local card=0
    if [[ "$device" =~ ^(plug)?hw:([0-9]+) ]]; then
        card="${BASH_REMATCH[2]}"
    fi
    echo "$card"
}

cmd_audio_ports() {
    load_config

    if ! command -v amixer >/dev/null 2>&1; then
        echo "amixer nie geïnstalleer nie."
        exit 1
    fi

    local card
    card=$(alsa_card_for_device "${ALSA_DEVICE:-default}")

    # "numid=NN,iface=CARD,name='Front Headphone Jack'" - numid word gebruik
    # (nie die naam nie) om cget te bevraagteken, want name= se aanhalings
    # kan op sommige kodeks se kontrole-name breek.
    local jacks
    jacks=$(amixer -c "$card" controls 2>/dev/null | grep "iface=CARD")

    local name caps jack_state jack_line jack_numid found=""
    while IFS= read -r name; do

        [ -z "$name" ] && continue

        # "pvolume" alleen is nie genoeg om ingang-toestelle (mikrofone,
        # hul "Boost"-verstelling) uit te sluit nie - party kodeks wys hul
        # mikrofoon-kontroles ook met 'n pvolume-vermoë (sytoon-monitor).
        case "$name" in
            *Mic*|*Boost*|*Capture*|*Input*) continue ;;
        esac

        caps=$(amixer -c "$card" sget "$name" 2>/dev/null | grep "Capabilities:")

        case "$caps" in
            *pvolume*) ;;
            *) continue ;;
        esac

        # Twee deurgange: soek eers spesifiek vir "...Out Jack" (bv. "Line
        # Out Jack") voor die algemener "$name Jack" - "Line" het BÉIDE 'n
        # "Line Jack" (lyn-INGANG se bespeuring) en 'n "Line Out Jack"
        # (die werklike uitset-poort se bespeuring), en sonder hierdie
        # volgorde sou die verkeerde een (ingang) gekies word.
        jack_state="onbekend"
        found=""

        while IFS= read -r jack_line; do
            case "$jack_line" in
                *"name='"*"$name"*"Out Jack'")
                    found="$jack_line"
                    break
                    ;;
            esac
        done <<< "$jacks"

        if [ -z "$found" ]; then
            while IFS= read -r jack_line; do
                case "$jack_line" in
                    *"name='"*"$name Jack'")
                        found="$jack_line"
                        break
                        ;;
                esac
            done <<< "$jacks"
        fi

        if [ -n "$found" ]; then
            jack_numid=$(echo "$found" | sed -n "s/numid=\([0-9]\+\),.*/\1/p")
            if amixer -c "$card" cget "numid=$jack_numid" 2>/dev/null | grep -q "values=on"; then
                jack_state="kabel ingeprop"
            else
                jack_state="geen kabel nie"
            fi
        fi

        local level
        level=$(amixer -c "$card" sget "$name" 2>/dev/null | sed -n 's/.*\[\([0-9]\+\)%\].*/\1/p' | head -1)

        local muted="ontdemp"
        amixer -c "$card" sget "$name" 2>/dev/null | grep -q '\[off\]' && muted="gedemp"

        printf '%-20s volume=%-5s demp=%-9s jack=%s\n' "$name" "${level:-?}%" "$muted" "$jack_state"

    done < <(amixer -c "$card" scontrols 2>/dev/null | sed -n "s/.*'\(.*\)',.*/\1/p")
}

SETTABLE_KEYS="STREAM_URL BACKUP_STREAM_URL MUSIC_WEIGHT SWEEPER_WEIGHT ALSA_DEVICE VOLUME AUDIO_PORT STATION_NAME STREAM_BUFFER_MAX SILENCE_THRESHOLD PRIMARY_SOURCE PRIMARY_NETWORK NETWORK_FAILOVER_DELAY NTFY_URL NTFY_TOKEN NOTIFY_MODEM_REMINDER STUDIO_HARBOR_PORT STUDIO_HARBOR_PASSWORD STUDIO_HARBOR_ALLOW"

# cmd_get - die stelbare instellings (SLEUTEL=waarde) vir die beheerpaneel.
# Wagwoorde/tokens word nooit gewys nie: net *** as dit gestel is.
cmd_get() {
    need_root "get"
    load_config
    local key val
    for key in $SETTABLE_KEYS; do
        val="${!key:-}"
        case "$key" in
            *PASSWORD*|*TOKEN*) [ -n "$val" ] && val="***" ;;
        esac
        echo "$key=$val"
    done
}

with_installer_config() {
    # persist_installer.sh verwyder doelbewus die installer se eie
    # config-kopie (om nie geheime te verdubbel nie) - herstel dit net
    # tydelik sodat die installer-skripte die nuwe waardes kan lees.
    mkdir -p "$INSTALLER_DIR/config"
    cp "$CONFIG_FILE" "$INSTALLER_DIR/config/environment.conf"

    set +e
    "$@"
    local status=$?
    set -e

    rm -f "$INSTALLER_DIR/config/environment.conf"
    return "$status"
}

cmd_set() {
    need_root "set <SLEUTEL> <WAARDE>"
    load_config

    if [ "$#" -lt 2 ]; then
        echo "Gebruik: radioctl set <SLEUTEL> <WAARDE>"
        echo "Sleutels: $SETTABLE_KEYS"
        exit 1
    fi

    local key="$1"
    local value="$2"

    case "$key" in
        STREAM_URL)
            is_valid_url "$value" || {
                echo "Ongeldige URL. Moet met http:// of https:// begin, geen aanhalingstekens/spasies nie."
                exit 1
            }
            ;;
        BACKUP_STREAM_URL|NTFY_URL)
            if [ -n "$value" ] && ! is_valid_url "$value"; then
                echo "Ongeldige URL. Moet met http:// of https:// begin, geen aanhalingstekens/spasies nie."
                echo "(Laat leeg - 'radioctl set $key \"\"' - om dit af te skakel.)"
                exit 1
            fi
            ;;
        MUSIC_WEIGHT|SWEEPER_WEIGHT|STREAM_BUFFER_MAX|SILENCE_THRESHOLD)
            if ! [[ "$value" =~ ^[0-9]+$ ]] || [ "$value" -lt 1 ]; then
                echo "Moet 'n positiewe heelgetal wees."
                exit 1
            fi
            ;;
        ALSA_DEVICE)
            is_valid_plain_text "$value" || {
                echo "Ongeldige ALSA-toestel."
                exit 1
            }
            ;;
        VOLUME)
            if ! [[ "$value" =~ ^[0-9]+$ ]] || [ "$value" -gt 100 ]; then
                echo "Volume moet 'n heelgetal tussen 0 en 100 wees."
                exit 1
            fi
            ;;
        AUDIO_PORT)
            if [ -n "$value" ]; then
                local card
                card=$(alsa_card_for_device "${ALSA_DEVICE:-default}")
                if ! amixer -c "$card" sget "$value" >/dev/null 2>&1; then
                    echo "Onbekende uitsetpoort '$value'. Loop 'radioctl audio-ports' vir 'n lys."
                    exit 1
                fi
                case "$value" in
                    Headphone|Surround|Center|LFE)
                        echo "Waarskuwing: '$value' dra gewoonlik nie die radio se klank in 2-kanaal-modus nie - moontlik hoor jy niks al verander die volume."
                        ;;
                esac
            fi
            ;;
        STATION_NAME)
            is_valid_plain_text "$value" || {
                echo "Sender naam mag nie aanhalingstekens, backticks, \$ of ; bevat nie."
                exit 1
            }
            ;;
        PRIMARY_SOURCE)
            case "$value" in
                1|2) ;;
                *)
                    echo "Moet 1 of 2 wees."
                    exit 1
                    ;;
            esac
            if [ "$value" = "2" ] && [ -z "${BACKUP_STREAM_URL:-}" ]; then
                echo "Kan nie Bron 2 as primêr stel nie - geen rugsteun-stroom is ingestel nie."
                exit 1
            fi
            ;;
        PRIMARY_NETWORK)
            case "$value" in
                ethernet|modem) ;;
                *)
                    echo "Moet 'ethernet' of 'modem' wees."
                    exit 1
                    ;;
            esac
            ;;
        NETWORK_FAILOVER_DELAY)
            if ! [[ "$value" =~ ^[0-9]+$ ]] || [ "$value" -lt 1 ]; then
                echo "Moet 'n positiewe heelgetal (sekondes) wees."
                exit 1
            fi
            ;;
        NTFY_TOKEN)
            if [ -n "$value" ] && ! [[ "$value" =~ ^[A-Za-z0-9_-]+$ ]]; then
                echo "Token mag net letters, syfers, _ en - bevat (laat leeg om af te skakel)."
                exit 1
            fi
            ;;
        NOTIFY_MODEM_REMINDER)
            if ! [[ "$value" =~ ^[0-9]+$ ]]; then
                echo "Moet 'n heelgetal (minute) wees; 0 skakel die herinnering af."
                exit 1
            fi
            ;;
        STUDIO_HARBOR_PORT)
            if ! [[ "$value" =~ ^[0-9]+$ ]] || [ "$value" -lt 1024 ] || [ "$value" -gt 65535 ]; then
                echo "Moet 'n poort tussen 1024 en 65535 wees."
                exit 1
            fi
            ;;
        STUDIO_HARBOR_PASSWORD)
            if [ -n "$value" ] && ! [[ "$value" =~ ^[A-Za-z0-9]{8,}$ ]]; then
                echo "Wagwoord: minstens 8 letters/syfers (laat leeg om die ateljee-harbor af te skakel)."
                exit 1
            fi
            # Sonder toegelate adresse laat die firewall net localhost deur:
            # die harbor sou "aan" wees maar BUTTM kan nooit koppel nie.
            if [ -n "$value" ] && [ -z "${STUDIO_HARBOR_ALLOW:-}" ]; then
                echo "Stel eers die ateljee se IP-adres(se) (STUDIO_HARBOR_ALLOW), anders kan BUTTM nie koppel nie."
                exit 1
            fi
            ;;
        STUDIO_HARBOR_ALLOW)
            local allow_re='^([0-9]{1,3}(\.[0-9]{1,3}){3}(/[0-9]{1,2})?( |$))+$'
            if [ -z "$value" ] && [ -n "${STUDIO_HARBOR_PASSWORD:-}" ]; then
                echo "Die ateljee-harbor is aan: 'n leë lys sou BUTTM stilweg blokkeer. Maak eers die wagwoord leeg om dit af te skakel."
                exit 1
            fi
            if [ -n "$value" ] && ! [[ "$value" =~ $allow_re ]]; then
                echo "Gebruik spasie-geskeide IPv4-adresse/-netwerke, bv. \"18.0.3.5 100.64.0.0/10\"."
                exit 1
            fi
            ;;
        *)
            echo "Onbekende of nie-verstelbare instelling: $key"
            echo "Beskikbaar: $SETTABLE_KEYS"
            exit 1
            ;;
    esac

    if [ ! -f "$CONFIG_FILE" ]; then
        echo "Konfigurasie ontbreek: $CONFIG_FILE"
        exit 1
    fi

    local tmp
    tmp=$(mktemp)

    grep -v "^${key}=" "$CONFIG_FILE" > "$tmp"
    printf '%s=%q\n' "$key" "$value" >> "$tmp"

    # 'n Primêre bron wat op Bron 2 staan, is betekenisloos sonder 'n
    # rugsteun-stroom (en verwys na 'n backup_radio wat dan glad nie
    # meer in radio.liq bestaan nie) - stel dit stil terug na 1 saam
    # met hierdie wysiging, i.p.v. 'n dooie verwysing agter te laat.
    local primary_reset_note=""
    if [ "$key" = "BACKUP_STREAM_URL" ] && [ -z "$value" ] && [ "${PRIMARY_SOURCE:-1}" = "2" ]; then
        grep -v '^PRIMARY_SOURCE=' "$tmp" > "${tmp}.2"
        mv "${tmp}.2" "$tmp"
        printf '%s=%q\n' "PRIMARY_SOURCE" "1" >> "$tmp"
        primary_reset_note=" Primêre bron is ook teruggestel na 1."
    fi

    # Klank-uitgang is 'n mengerbeheer van die OU klankkaart; op 'n ander
    # kaart bestaan dit dalk nie en volume.sh se amixer sou faal.
    if [ "$key" = "ALSA_DEVICE" ] && [ "$value" != "${ALSA_DEVICE:-}" ] && [ -n "${AUDIO_PORT:-}" ]; then
        grep -v '^AUDIO_PORT=' "$tmp" > "${tmp}.2"
        mv "${tmp}.2" "$tmp"
        printf '%s=%q\n' "AUDIO_PORT" "" >> "$tmp"
        primary_reset_note=" Klank-uitgang is teruggestel na verstek (nuwe klankkaart)."
    fi

    install -m 600 -o radio-orania -g audio "$tmp" "$CONFIG_FILE"
    rm -f "$tmp"

    case "$key" in
        STREAM_URL|BACKUP_STREAM_URL|MUSIC_WEIGHT|SWEEPER_WEIGHT|ALSA_DEVICE|STREAM_BUFFER_MAX|SILENCE_THRESHOLD|PRIMARY_SOURCE)
            if [ ! -f "$INSTALLER_DIR/scripts/liquidsoap.sh" ]; then
                echo "$key gestoor, maar kon nie outomaties toegepas word nie (installer ontbreek)."
            elif with_installer_config bash "$INSTALLER_DIR/scripts/liquidsoap.sh" >/dev/null; then
                systemctl restart radio-orania.service
                echo "$key opgedateer na '$value' en toegepas.$primary_reset_note"
            else
                echo "$key gestoor, maar kon nie toegepas word nie - die nuwe waarde het Liquidsoap se kontrole gedruip."
                exit 1
            fi
            ;;
        STUDIO_HARBOR_PORT|STUDIO_HARBOR_PASSWORD|STUDIO_HARBOR_ALLOW)
            # Firewall eerste, sodat die poort nooit oop is sonder beperking nie.
            if [ ! -f "$INSTALLER_DIR/scripts/harbor.sh" ]; then
                echo "$key gestoor, maar kon nie outomaties toegepas word nie (installer ontbreek)."
            elif ! with_installer_config bash "$INSTALLER_DIR/scripts/harbor.sh" >/dev/null; then
                echo "$key gestoor, maar die harbor-firewall kon nie toegepas word nie."
                exit 1
            elif [ "$key" = "STUDIO_HARBOR_ALLOW" ]; then
                echo "$key opgedateer na '$value' en toegepas."
            elif with_installer_config bash "$INSTALLER_DIR/scripts/liquidsoap.sh" >/dev/null; then
                systemctl restart radio-orania.service
                echo "$key opgedateer en toegepas."
            else
                echo "$key gestoor, maar kon nie toegepas word nie - die nuwe waarde het Liquidsoap se kontrole gedruip."
                exit 1
            fi
            ;;
        PRIMARY_NETWORK|NETWORK_FAILOVER_DELAY)
            if ! systemctl list-unit-files radio-network-watchdog.service >/dev/null 2>&1 ||
               ! systemctl is-enabled --quiet radio-network-watchdog.service 2>/dev/null; then
                echo "$key gestoor, maar modem-failover is nie aktief nie - het geen effek totdat dit aangeskakel word nie."
            elif systemctl restart radio-network-watchdog.service; then
                echo "$key opgedateer na '$value' en toegepas."
            else
                echo "$key gestoor, maar kon nie toegepas word nie."
                exit 1
            fi
            ;;
        VOLUME|AUDIO_PORT)
            if [ ! -f "$INSTALLER_DIR/scripts/volume.sh" ]; then
                echo "$key gestoor, maar kon nie outomaties toegepas word nie (installer ontbreek)."
            elif with_installer_config bash "$INSTALLER_DIR/scripts/volume.sh" >/dev/null; then
                echo "$key opgedateer na '$value' en toegepas."
            else
                echo "$key gestoor, maar kon nie toegepas word nie."
                exit 1
            fi
            ;;
        STATION_NAME)
            if [ ! -f "$INSTALLER_DIR/scripts/service.sh" ]; then
                echo "$key gestoor, maar kon nie outomaties toegepas word nie (installer ontbreek)."
            elif with_installer_config bash "$INSTALLER_DIR/scripts/service.sh" >/dev/null; then
                echo "$key opgedateer na '$value' en toegepas."
            else
                echo "$key gestoor, maar kon nie toegepas word nie."
                exit 1
            fi
            ;;
        NTFY_URL|NTFY_TOKEN|NOTIFY_MODEM_REMINDER)
            if [ ! -f "$INSTALLER_DIR/scripts/notify.sh" ]; then
                echo "$key gestoor, maar kon nie outomaties toegepas word nie (installer ontbreek)."
            elif with_installer_config bash "$INSTALLER_DIR/scripts/notify.sh" >/dev/null; then
                echo "$key opgedateer en toegepas."
            else
                echo "$key gestoor, maar kon nie toegepas word nie."
                exit 1
            fi
            ;;
    esac
}

cmd_passwords() {
    need_root "passwords"

    load_config

    echo "=== Wagwoorde ==="
    echo

    if [ -f "$BASE_DIR/filebrowser/credentials.txt" ]; then
        echo "-- File Browser --"
        cat "$BASE_DIR/filebrowser/credentials.txt"
        echo
    fi

    if [ -f "$BASE_DIR/config/radio-admin-credentials.txt" ]; then
        echo "-- Beheerpaneel (radio-admin) --"
        cat "$BASE_DIR/config/radio-admin-credentials.txt"
        echo
    fi

    if [ -n "${ICECAST_SOURCE_PASSWORD:-}" ]; then
        echo "-- Monitor-aftakking (Icecast bron-wagwoord) --"
        echo "$ICECAST_SOURCE_PASSWORD"
        echo
    fi

    if [ -n "${STUDIO_HARBOR_PASSWORD:-}" ]; then
        echo "-- Ateljee-harbor (BUTTM: Icecast, mount /ateljee, gebruiker source) --"
        echo "Poort: ${STUDIO_HARBOR_PORT:-8010}"
        echo "Wagwoord: $STUDIO_HARBOR_PASSWORD"
    fi
}

cmd_uninstall() {
    need_root "uninstall"

    if [ ! -f "$INSTALLER_DIR/uninstall.sh" ]; then
        echo "Uninstaller nie gevind by $INSTALLER_DIR nie."
        exit 1
    fi

    bash "$INSTALLER_DIR/uninstall.sh"
}

cmd_reconfigure() {
    need_root "reconfigure"

    if [ ! -f "$INSTALLER_DIR/install.sh" ]; then
        echo "Installer nie gevind by $INSTALLER_DIR nie."
        echo "Klone die repo weer en loop: sudo bash install.sh"
        exit 1
    fi

    bash "$INSTALLER_DIR/install.sh"
}

cmd_update() {
    need_root "update"

    if [ ! -d "$INSTALLER_DIR/.git" ]; then
        echo "Geen git-geskiedenis by $INSTALLER_DIR nie; kan nie outomaties opdateer nie."
        echo "Laai die repo handmatig weer af (sien README) en loop install.sh weer."
        exit 1
    fi

    git -C "$INSTALLER_DIR" pull --ff-only
    bash "$INSTALLER_DIR/install.sh"
}

usage() {
    cat << EOF
Radio Orania Beheerpaneel

Gebruik: radioctl <opdrag>

  dash           Bring die beheerpaneel-skerm terug
  status         Wys huidige status van alle dienste
  start          Begin die radio-diens
  stop           Stop die radio-diens
  restart        Herbegin die radio-diens
  logs [-f]      Wys onlangse logs (-f om te volg)
  test-stream    Toets of die stroom URL bereikbaar is
  media          Wys File Browser toegangsbesonderhede
  monitor-url    Wys die netwerk-URL om die op-lug mengsel te monitor
  backup         Skep 'n rugsteun van die mediavouer
  bufferstat     Wys die regstreekse netwerk-buffer van die aktiewe bron
  audio-ports    Wys elke aux-uitsetpoort met volume, demp en jack-status
  datausage      Wys data-verbruik vandag/hierdie maand (vnstat)
  modem          Wys modem-SIM, sein, nommer en data (soos die watchdog laas gelees het)
  sysstats       Wys CPU-las, geheue, skyfspasie en CPU-temperatuur
  get            Wys die stelbare instellings (wagwoorde weggesteek)
  set <S> <W>    Verander 'n instelling ($SETTABLE_KEYS)
  wissel <T>     Wissel bron: 1, 2, musiek, of outomaties (tydelik)
  passwords      Wys al die gestoorde wagwoorde
  reconfigure    Loop die opstelling-assistent weer
  update         Trek die jongste weergawe en herinstalleer
  uninstall      Verwyder die hele installasie

  Foutsimulasie (TOETS-oortjie op die beheerpaneel-skerm):
  test-source-status <1|2>   Wys of bron 1/2 tans gestop (gesimuleer) is
  test-source-stop <1|2>     Simuleer bron 1/2 se wegval
  test-source-start <1|2>    Herstel bron 1/2
  test-internet-status       Wys of die toets-internetblokkade tans aktief is
  test-internet-block        Blokkeer alle nuwe uitgaande verkeer (60s outo-herstel)
  test-internet-restore      Herstel internet dadelik
  test-service-crash         Maak radio-orania.service dood (toets outo-herstel)
  test-notify                Stuur een toets-kennisgewing na ntfy
  test-soundcard             Speel 'n toets-toon na die ALSA-toestel
EOF
}

case "${1:-}" in
    dash)         cmd_dash ;;
    status)       shift
                  if [ "${1:-}" = "--kv" ]; then cmd_status_kv; else cmd_status "${1:-}"; fi ;;
    modem)        cmd_modem ;;
    start)        cmd_start ;;
    stop)         cmd_stop ;;
    restart)      cmd_restart ;;
    logs)         shift; cmd_logs "${1:-}" ;;
    test-stream)  cmd_test_stream ;;
    media)        cmd_media ;;
    monitor-url)  cmd_monitor_url ;;
    backup)       cmd_backup ;;
    bufferstat)   cmd_bufferstat ;;
    audio-ports)  cmd_audio_ports ;;
    datausage)    cmd_datausage ;;
    sysstats)     cmd_sysstats ;;
    get)          cmd_get ;;
    set)          shift; cmd_set "$@" ;;
    wissel)       shift; cmd_wissel "${1:-}" ;;
    passwords)    cmd_passwords ;;
    reconfigure)  cmd_reconfigure ;;
    update)       cmd_update ;;
    uninstall)    cmd_uninstall ;;
    test-source-status)   shift; cmd_test_source_status "${1:-}" ;;
    test-source-stop)     shift; cmd_test_source_stop "${1:-}" ;;
    test-source-start)    shift; cmd_test_source_start "${1:-}" ;;
    test-internet-status)  cmd_test_internet_status ;;
    test-internet-block)   cmd_test_internet_block ;;
    test-internet-restore) cmd_test_internet_restore ;;
    test-service-crash)    cmd_test_service_crash ;;
    test-notify)           cmd_test_notify ;;
    test-soundcard)        cmd_test_soundcard ;;
    ""|-h|--help|help) usage ;;
    *)
        echo "Onbekende opdrag: ${1:-}"
        echo
        usage
        exit 1
        ;;
esac
