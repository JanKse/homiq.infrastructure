#!/bin/bash
# Záloha konfigurácií a dát do backups/<dátum>.tar.gz
# Použitie: ./backup.sh [--stop]
#   --stop  počas kopírovania zastaví kontajnery (konzistentné databázy, krátky výpadok)
# Archív obsahuje heslá a privátne kľúče: ulož ho na šifrované miesto.
set -euo pipefail
umask 077

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'
log()  { echo -e "${GREEN}[✓]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

ARCHIVE="backups/$(date +%Y-%m-%d_%H-%M-%S).tar.gz"
mkdir -p backups

existing=()
for item in homeassistant/config nodered/data zigbee2mqtt/data grafana/data \
    mosquitto/config mosquitto/data uptime-kuma/data influxdb/data wireguard \
    adguard/conf adguard/work portainer/data esphome/config certs nginx \
    .env docker-compose.yml; do
    if [ -e "$item" ]; then
        existing+=("$item")
    else
        warn "  chýba: $item"
    fi
done

if [ "${1:-}" = "--stop" ]; then
    trap 'docker compose start' EXIT
    log "Zastavujem kontajnery..."
    docker compose stop
else
    warn "Kontajnery bežia, databázy nemusia byť konzistentné. Pre istotu použi --stop."
fi

log "Zálohujem do $ARCHIVE ..."

# Cesty idú do archívu celé, takže sa priečinky data/ a config/ neprepíšu.
# tar vráti 1, ak sa súbor počas čítania zmenil; vyšší kód je chyba.
rc=0
tar -czf "$ARCHIVE" "${existing[@]}" || rc=$?
if [ "$rc" -gt 1 ]; then
    rm -f "$ARCHIVE"
    echo "Záloha zlyhala (tar: $rc)." >&2
    exit "$rc"
fi
[ "$rc" -eq 1 ] && warn "Niektoré súbory sa počas zálohy zmenili."

tar -tzf "$ARCHIVE" > /dev/null
log "Záloha: $ARCHIVE ($(du -h "$ARCHIVE" | cut -f1))"
