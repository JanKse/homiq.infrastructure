#!/bin/bash
# Spúšťa WireGuard (PostUp) vnútri kontajnera: vpn-firewall.sh <rozhranie> <HOST_IP>
# VPN klienti: HTTPS + DNS na homelab a internet. Privátne siete sú blokované.
set -euo pipefail

WG_IF="${1:-wg0}"
HOST_IP="${2:-10.10.10.100}"

iptables -N VPN_FW 2>/dev/null || true
iptables -F VPN_FW
if ! iptables -C FORWARD -j VPN_FW 2>/dev/null; then
    iptables -A FORWARD -j VPN_FW
fi

iptables -A VPN_FW -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
iptables -A VPN_FW -i ${WG_IF} -d ${HOST_IP} -p tcp --dport 443 -j ACCEPT
iptables -A VPN_FW -i ${WG_IF} -d ${HOST_IP} -p tcp --dport 53 -j ACCEPT
iptables -A VPN_FW -i ${WG_IF} -d ${HOST_IP} -p udp --dport 53 -j ACCEPT
iptables -A VPN_FW -i ${WG_IF} -d 10.0.0.0/8 -j DROP
iptables -A VPN_FW -i ${WG_IF} -d 172.16.0.0/12 -j DROP
iptables -A VPN_FW -i ${WG_IF} -d 192.168.0.0/16 -j DROP
iptables -A VPN_FW -i ${WG_IF} -j ACCEPT

if ! iptables -t nat -C POSTROUTING -o eth+ -j MASQUERADE 2>/dev/null; then
    iptables -t nat -A POSTROUTING -o eth+ -j MASQUERADE
fi
