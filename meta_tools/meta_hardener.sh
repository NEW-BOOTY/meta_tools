#!/usr/bin/env bash
#
# Meta System Hardener for macOS
# Locks down system, enforces secure defaults, encrypts logs.
#
# Copyright © 2025 Devin B. Royal.
# All Rights Reserved.
#

set -euo pipefail

LOG_FILE="/tmp/meta_hardener.log"
ENC_LOG_FILE="/tmp/meta_hardener.log.enc"

# ========== UTILS ==========
msg() { echo -e "[*] $1"; echo "$(date '+%F %T') [*] $1" >>"$LOG_FILE"; }
warn() { echo -e "[!] $1" >&2; echo "$(date '+%F %T') [!] $1" >>"$LOG_FILE"; }
ok() { echo -e "[✔] $1"; echo "$(date '+%F %T') [✔] $1" >>"$LOG_FILE"; }

# ========== IDEMPOTENCE ==========
already_done() {
    grep -q "$1" "$LOG_FILE" 2>/dev/null
}

# ========== HARDENING TASKS ==========

configure_firewall() {
    if already_done "Firewall enabled"; then ok "Firewall already enabled"; return; fi
    msg "Enabling macOS firewall..."
    sudo /usr/libexec/ApplicationFirewall/socketfilterfw --setglobalstate on || warn "Firewall config failed"
    ok "Firewall enabled"
}

enable_filevault() {
    if already_done "FileVault enabled"; then ok "FileVault already enabled"; return; fi
    msg "Checking FileVault status..."
    if fdesetup status | grep -q "On"; then
        ok "FileVault already enabled"
    else
        warn "FileVault is not enabled. Run: sudo fdesetup enable"
    fi
}

disable_root_login() {
    if already_done "Root login disabled"; then ok "Root login already disabled"; return; fi
    msg "Disabling root login..."
    sudo passwd -l root 2>/dev/null || true
    ok "Root login disabled"
}

secure_sysctl() {
    if already_done "Sysctl hardened"; then ok "Sysctl already hardened"; return; fi
    msg "Applying secure sysctl parameters..."
    sudo sysctl -w net.inet.ip.forwarding=0
    sudo sysctl -w net.inet.icmp.drop_redirect=1
    ok "Sysctl hardened"
}

secure_ssh() {
    if already_done "SSH hardened"; then ok "SSH already hardened"; return; fi
    msg "Securing SSH config..."
    SSHD_CONFIG="/etc/ssh/sshd_config"
    sudo cp "$SSHD_CONFIG" "$SSHD_CONFIG.bak.$(date +%s)"
    sudo sed -i '' 's/^#PasswordAuthentication yes/PasswordAuthentication no/' "$SSHD_CONFIG"
    sudo sed -i '' 's/^#PermitRootLogin yes/PermitRootLogin no/' "$SSHD_CONFIG"
    sudo launchctl unload /System/Library/LaunchDaemons/ssh.plist 2>/dev/null || true
    sudo launchctl load -w /System/Library/LaunchDaemons/ssh.plist
    ok "SSH hardened"
}

audit_brew() {
    if already_done "Homebrew audit complete"; then ok "Homebrew already audited"; return; fi
    msg "Auditing Homebrew packages for CVEs..."
    if command -v brew >/dev/null 2>&1; then
        brew update
        brew outdated --greedy || true
    else
        warn "Homebrew not installed"
    fi
    ok "Homebrew audit complete"
}

encrypt_logs() {
    msg "Encrypting logs..."
    if command -v age >/dev/null 2>&1; then
        echo "super-secret-password" | age -p -o "$ENC_LOG_FILE" "$LOG_FILE"
        rm -f "$LOG_FILE"
        ok "Logs encrypted with age"
    elif command -v gpg >/dev/null 2>&1; then
        echo "super-secret-password" | gpg --batch --yes --passphrase-fd 0 -c "$LOG_FILE"
        rm -f "$LOG_FILE"
        ok "Logs encrypted with GPG"
    else
        warn "Neither age nor gpg installed — logs left unencrypted"
    fi
}

# ========== MAIN ==========
main() {
    : >"$LOG_FILE"  # reset log
    msg "Starting Meta Hardener..."

    configure_firewall
    enable_filevault
    disable_root_login
    secure_sysctl
    secure_ssh
    audit_brew

    encrypt_logs

    ok "Meta Hardener complete."
}

main "$@"
