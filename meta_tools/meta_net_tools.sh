#!/usr/bin/env bash
# meta_net_tools.sh
# Network & security quick toolkit: nmap, tcpdump, lsof, whois, traceroute, quick WireGuard helper
# Usage:
#   ./meta_net_tools.sh menu
#   ./meta_net_tools.sh scan 192.168.1.0/24
#   ./meta_net_tools.sh capture iface output.pcap  (needs sudo)
#   ./meta_net_tools.sh topconn
#   ./meta_net_tools.sh whois example.com
#   ./meta_net_tools.sh trace example.com
#   ./meta_net_tools.sh wg-status
#   ./meta_net_tools.sh wg-up /path/to/wgconf
#   ./meta_net_tools.sh wg-down interface
# Notes: installs missing tools via brew (if brew available)
# Copyright © 2025 Devin B. Royal. All Rights Reserved.

set -euo pipefail
IFS=$'\n\t'

check_brew_install() {
  if ! command -v "$1" >/dev/null 2>&1; then
    if command -v brew >/dev/null 2>&1; then
      echo "Installing $1 via brew..."
      brew install "$1"
    else
      echo "Tool $1 missing and brew not available. Please install $1 manually."
      return 1
    fi
  fi
  return 0
}

menu() {
  cat <<EOF
meta_net_tools menu:
  scan <subnet|host>         Run nmap quick scan
  capture <iface> <out.pcap> Capture with tcpdump (sudo)
  topconn                    Show top connections (lsof/netstat)
  whois <host>
  trace <host>
  wg-up <wgconf>             Bring up WireGuard config (sudo)
  wg-down <iface>            Bring down WireGuard interface (sudo)
  wg-status                  Show wg quick status
EOF
}

do_scan() {
  local target="${1:-}"
  [[ -n "$target" ]] || { echo "Provide target"; exit 1; }
  check_brew_install nmap
  nmap -Pn -sV -T4 "$target"
}

do_capture() {
  local iface="$1"; local out="$2"
  [[ -n "$iface" && -n "$out" ]] || { echo "capture <iface> <out.pcap>"; exit 1; }
  sudo tcpdump -i "$iface" -w "$out"
}

do_topconn() {
  if command -v lsof >/dev/null 2>&1; then
    lsof -i -P -n | awk '{print $1,$2,$9}' | sed 's/  */ /g' | sort | uniq -c | sort -nr | head -n 30
  else
    netstat -nat | head -n 50
  fi
}

do_whois() {
  local host="$1"
  check_brew_install whois
  whois "$host"
}

do_trace() {
  local host="$1"
  traceroute "$host" || tracepath "$host" || mtr -r -c 5 "$host"
}

do_wg_up() {
  local conf="$1"
  [[ -f "$conf" ]] || { echo "WireGuard config not found: $conf"; exit 1; }
  check_brew_install wireguard-tools || true
  sudo wg-quick up "$conf"
}

do_wg_down() {
  local iface="$1"
  sudo wg-quick down "$iface"
}

do_wg_status() {
  if command -v wg >/dev/null 2>&1; then
    sudo wg show
  else
    echo "wg not installed"
  fi
}

case "${1:-menu}" in
  menu) menu ;;
  scan) do_scan "$2" ;;
  capture) do_capture "$2" "$3" ;;
  topconn) do_topconn ;;
  whois) do_whois "$2" ;;
  trace) do_trace "$2" ;;
  wg-up) do_wg_up "$2" ;;
  wg-down) do_wg_down "$2" ;;
  wg-status) do_wg_status ;;
  *) menu ;;
esac

# End meta_net_tools.sh
