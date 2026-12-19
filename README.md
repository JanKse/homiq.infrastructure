# homiq.infrastructure

> **EN:** Infrastructure-as-code for a home IoT lab: Docker services in an LXC container on Proxmox,
> 802.1Q VLAN segmentation (servers / IoT / VPN), Nginx reverse proxy with a private CA,
> Mosquitto MQTT, Zigbee2MQTT, Home Assistant, Node-RED, InfluxDB + Grafana, ESPHome, WireGuard, AdGuard DNS, Portainer and Uptime Kuma.
> Setup is scripted end to end (`setup-proxmox-network.sh` → `create-lxc.sh` → `bootstrap-lxc.sh` → `setup.sh`).
> Documentation below is in Slovak.

Infraštruktúra pre domáci homelab — Docker kontajnery bežiace v LXC na Proxmoxe,
s VLAN segmentáciou siete.

Sieťový návrh: [`vlan/network-vlan.md`](vlan/network-vlan.md)

---

## Štruktúra repozitára

```
novlan/           — základná verzia (bez VLANov)
  proxmox/        — skripty spúšťané na Proxmox hoste
  network.md      — popis siete
vlan/             — VLAN verzia  ← odporúčaná
  proxmox/        — skripty spúšťané na Proxmox hoste
  nginx/          — konfigurácia reverse proxy
  network-vlan.md — návrh siete a VLAN konfigurácia switchu
  docker-compose.yml
  setup.sh        — prvotná inštalácia v LXC
  teardown.sh     — zastavenie / mazanie
  backup.sh       — záloha
```

---

## VLAN verzia — postup inštalácie

### Prerekvizity

- **Proxmox** nainštalovaný na serveri
- **Managed switch** s podporou 802.1Q VLAN taggovania
  (napr. TP-Link TL-SG108E ~25€)
- **Zigbee USB dongle** (napr. Sonoff Zigbee 3.0 USB Dongle Plus)

### VLAN schéma

| VLAN | Subnet | Účel |
|------|--------|------|
| 10 | `10.10.10.0/24` | Servery (LXC homelab) |
| 20 | `10.10.20.0/24` | IoT zariadenia (senzory, smart plugy) |
| 30 | `10.10.30.0/24` | VPN klienti (WireGuard) |

---

## Krok 1 — Sieť na Proxmoxe

Spusti **na Proxmox hoste** (cez SSH alebo Shell v UI):

```bash
bash vlan/proxmox/setup-proxmox-network.sh
```

Skript:
- použije existujúci `vmbr0` ako VLAN-aware bridge (single-NIC model)
- pridá sub-interfaces `vmbr0.10`, `vmbr0.20`, `vmbr0.30`
- **NEVYTVÁRA vmbr1** (zabráni konfliktu dvoch bridgov na jednom porte)
- zapne IP forwarding
- nastaví `iptables` firewall pravidlá (IoT izolovaný od internetu a LAN)

> `vmbr0` musí mať v `/etc/network/interfaces` nastavené `bridge-vlan-aware yes`.
> **REBOOT Proxmox** po spustení skriptu (`sudo shutdown -r now`).

---

## Krok 2 — Vytvorenie .env súboru

V adresári `vlan/` vytvor `.env` súbor:

```bash
# identita kontajnera
CT_ID=200
CT_NAME=homelab

# siete
CT_IP=10.10.10.100/24
CT_GW=10.10.10.1
CT_IOT_IP=10.10.20.1/24
VLAN_SERVERS_ID=10
VLAN_IOT_ID=20
VLAN_VPN_ID=30

# domáca LAN (odkiaľ pristupuješ na služby)
HOME_LAN_CIDR=192.168.0.0/24

# domény
DOMAIN_SUFFIX=.home
HOST_IP=10.10.10.100

# heslá
GRAFANA_PASSWORD=zmenMa123
INFLUXDB_PASSWORD=zmenMa123
INFLUXDB_TOKEN=zmenMa_dlhy_token
MQTT_USER=mqtt
MQTT_PASSWORD=zmenMa123

# certifikáty
CERT_DAYS=3650
CA_SUBJECT="/CN=HomeLab CA/O=HomeLab"
```

---

## Krok 3 — Vytvorenie LXC kontajnera

Spusti **na Proxmox hoste**:

```bash
bash vlan/proxmox/create-lxc.sh
```

Skript vytvorí LXC 200 s dvoma sieťovými rozhraniami:
- `eth0` → VLAN 10 (`10.10.10.100/24`) cez `vmbr0` — hlavná sieť
- `eth1` → VLAN 20 (`10.10.20.1/24`) cez `vmbr0` — IoT gateway

Potom skopíruje `vlan/proxmox/bootstrap-lxc.sh` do kontajnera a vypíše ďalší krok.

---

## Krok 4 — Bootstrap LXC

Spusti **vo vnútri LXC kontajnera** (alebo cez `pct exec`):

```bash
# možnosť A — priamo na Proxmox hoste
pct exec 200 -- /root/bootstrap-lxc.sh

# možnosť B — po prihlásení do LXC (ssh root@10.10.10.100)
/root/bootstrap-lxc.sh
```

Bootstrap nainštaluje Docker, nastaví timezone, IP forwarding, a overí sieťové rozhrania.

---

## Krok 5 — Kopírovanie súborov do LXC

**Z Proxmox hosta** alebo z lokálneho PC:

```bash
scp -r vlan/* root@10.10.10.100:/opt/homelab/
```

---

## Krok 6 — Spustenie setup

Prihlás sa do LXC a spusti setup:

```bash
ssh root@10.10.10.100
cd /opt/homelab
nano .env          # skontroluj a uprav heslá
./setup.sh
```

Setup:
- vygeneruje SSL certifikáty (self-signed CA)
- vytvorí konfigurácie pre Mosquitto, Zigbee2MQTT, Home Assistant, AdGuard
- spustí všetky Docker kontajnery

---

## Krok 7 — Managed Switch

Nakonfiguruj VLAN tagging na switchi podľa [`vlan/network-vlan.md`](vlan/network-vlan.md):

| Port | VLAN 1 | VLAN 10 | VLAN 20 | Zariadenie |
|------|--------|---------|---------|-----------|
| 1 | Tagged | Tagged | Tagged | → Proxmox |
| 2 | Tagged | Tagged | Tagged | → Router |
| 3 | Untagged | — | — | PC / TV |
| 5 | — | — | Untagged | WiFi AP (IoT) |
| 6 | — | Untagged | — | NAS |

---

## Prístup k službám

Po spustení sú služby dostupné cez HTTPS (port 443) na `10.10.10.100`:

| Služba | Adresa |
|--------|--------|
| Home Assistant | `https://ha.home` |
| Grafana | `https://grafana.home` |
| Node-RED | `https://nodered.home` |
| Portainer | `https://portainer.home` |
| AdGuard DNS | `https://adguard.home` |
| Uptime Kuma | `https://kuma.home` |
| Zigbee2MQTT | `https://z2mqtt.home` |
| ESPHome | `http://10.10.10.100:6052` |

> AdGuard DNS (`10.10.10.100:53`) musí byť nastavený ako DNS server na routeri
> alebo priamo v zariadeniach, aby fungovalo `*.home` rozlíšenie.

---

## Správa

```bash
# zastavenie / zmazanie kontajnerov
cd /opt/homelab && ./teardown.sh

# USB Zigbee dongle pridaný neskôr
bash vlan/proxmox/add-usb.sh 200 /dev/ttyUSB0   # na Proxmox hoste

# logy Docker kontajnera
docker compose logs -f homeassistant

# stav všetkých kontajnerov
docker compose ps
```
