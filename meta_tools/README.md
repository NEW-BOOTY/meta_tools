# Meta Tools Suite for macOS

**Version:** 1.0  
**Author:** Devin B. Royal  
**Copyright © 2025 Devin B. Royal. All Rights Reserved.**

---

## Overview

The **Meta Tools Suite** is a collection of production-ready bash scripts designed to:

- Harden macOS security
- Backup and restore development environments
- Bootstrap projects quickly
- Provide AI/ML development setup
- Optimize and clean systems
- Run network/security tooling

All scripts are orchestrated through a single **launcher script**: `meta_all.sh`, which ensures **idempotent execution**, logging, and encrypted audit trails.

---

## Scripts Included

| Script | Purpose |
|--------|---------|
| `meta_hardener.sh` | Lock down macOS after dev setup (firewall, SSH, FileVault, sysctl, audit Homebrew packages) |
| `meta_backup.sh` | Backup Homebrew packages, IDE settings, `.ssh`, `.gitconfig`, databases |
| `meta_restore.sh` | Restore a development environment from backup |
| `meta_net_tools.sh` | Networking & security toolkit (nmap, tcpdump, VPN quick connect) |
| `meta_ai_env.sh` | AI/ML environment installer (Python, PyTorch, TensorFlow, HuggingFace, Jupyter) |
| `meta_cleaner.sh` | Free disk space, clean caches, optimize performance |
| `meta_project.sh` | Quickly bootstrap new projects (Java, Node, Python) with folder structure, git, README, LICENSE |
| `meta_all.sh` | Orchestrates all scripts, ensures executable permissions, tracks idempotent runs |

---

## Quick Start

1. **Clone or copy the repository:**

```bash
mkdir -p ~/meta_tools
cp meta_*.sh ~/meta_tools/
cd ~/meta_tools

2. Make scripts executable:
chmod +x *.sh

3. Run the launcher (idempotent, auto-skips completed scripts):
sudo ./meta_all.sh

4. Re-run specific scripts if needed:
rm ~/.meta_done/meta_cleaner.sh.done
sudo ./meta_all.sh

Logging & Encryption
- Logs for meta_hardener.sh are stored in ~/.meta_hardener/ and automatically encrypted via GPG (or symmetric AES256 fallback).
- Other scripts may create logs in their work directories.

Requirements
- macOS 12+
- Bash 5+ (or macOS default)
- gpg for log encryption (optional, will fallback to symmetric encryption)
- brew for package management
- Sudo privileges for system hardening and network tools

Notes
- Designed for developers and sysadmins.
- Idempotent: running meta_all.sh multiple times won’t redo completed scripts unless manually cleared.
- Scripts can be extended with additional features (e.g., Trivy vulnerability scanning, AI model auto-download).