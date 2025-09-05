#!/usr/bin/env bash
# meta_cleaner.sh
# Clean & optimize developer workstation: brew cleanup, caches, docker prune, remove old kernels, clear node_modules caches
# Usage:
#  ./meta_cleaner.sh        # interactive prompts for major destructive actions
#  ./meta_cleaner.sh --auto # run non-interactively with defaults
#  ./meta_cleaner.sh --docker  # only docker cleanup
#  ./meta_cleaner.sh --brew    # only brew cleanup
# Note: Some operations may require sudo (database vacuum, deleting system caches)
# Copyright © 2025 Devin B. Royal. All Rights Reserved.

set -euo pipefail
IFS=$'\n\t'

AUTO=0
case "${1:-}" in
  --auto) AUTO=1 ;;
  --docker) ACTION="docker" ;;
  --brew) ACTION="brew" ;;
  *) ACTION="${1:-all}" ;;
esac

confirm() {
  if [[ $AUTO -eq 1 ]]; then return 0; fi
  read -rp "$1 [y/N]: " ans
  [[ "${ans:-N}" =~ ^[Yy]$ ]]
}

do_brew_cleanup() {
  if ! command -v brew >/dev/null 2>&1; then
    echo "brew not found"
    return
  fi
  echo "Updating and cleaning brew..."
  brew update || true
  brew upgrade || true
  brew cleanup -s || true
  brew autoremove || true
  echo "Brew cleanup done"
}

do_docker_cleanup() {
  if ! command -v docker >/dev/null 2>&1; then
    echo "docker not found; skipping docker cleanup"
    return
  fi
  echo "Pruning unused docker objects..."
  docker system prune -af || true
  docker volume prune -f || true
  echo "Docker cleanup done"
}

do_cache_purge() {
  echo "Purging macOS user caches (~/Library/Caches) — this may free space"
  if confirm "Purge ~/Library/Caches? This will remove user caches." ; then
    rm -rf "$HOME/Library/Caches/"* || true
    echo "User caches purged"
  fi
}

do_node_cleanup() {
  if confirm "Remove node_modules from Projects directory? (recursively)"; then
    find "$HOME/Projects" -type d -name node_modules -prune -exec rm -rf '{}' + 2>/dev/null || true
    echo "Removed node_modules"
  fi
}

do_python_cleanup() {
  if confirm "Remove Python caches (__pycache__) from Projects?"; then
    find "$HOME/Projects" -type d -name __pycache__ -prune -exec rm -rf '{}' + 2>/dev/null || true
    echo "Removed Python caches"
  fi
}

do_db_optimize() {
  if confirm "Attempt to vacuum PostgreSQL databases? Requires psql and appropriate permissions"; then
    if command -v psql >/dev/null 2>&1; then
      # best-effort for all databases
      echo "Running VACUUM FULL on postgres (may take long)"
      psql -c "VACUUM FULL;" || warn "VACUUM may have failed"
    else
      echo "psql not found; skip"
    fi
  fi
}

case "$ACTION" in
  all)
    do_brew_cleanup
    do_docker_cleanup
    do_cache_purge
    do_node_cleanup
    do_python_cleanup
    do_db_optimize
    ;;
  brew) do_brew_cleanup ;;
  docker) do_docker_cleanup ;;
  caches) do_cache_purge ;;
  node) do_node_cleanup ;;
  python) do_python_cleanup ;;
  db) do_db_optimize ;;
  *)
    echo "Unknown action: $ACTION"
    exit 1
    ;;
esac

echo "Cleanup finished."
# End meta_cleaner.sh
