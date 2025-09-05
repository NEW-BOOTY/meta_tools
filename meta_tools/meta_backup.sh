#!/usr/bin/env bash
# meta_backup.sh
# Backup script for dev environment with encryption (GPG or age) and options
# Usage:
#   ./meta_backup.sh -b           # create backup (default dest: ~/MetaBackups)
#   ./meta_backup.sh -b -d DIR    # create backup to DIR
#   ./meta_backup.sh -b -g        # create + encrypt using GPG public key if present
#   ./meta_backup.sh -b -a        # create + encrypt with age (requires age)
#   ./meta_backup.sh -l           # list backups
#   ./meta_backup.sh -r FILE      # restore from FILE (calls meta_restore.sh for safe restore)
#   ./meta_backup.sh -c DAYS      # cleanup backups older than DAYS (default 30)
# Notes: run interactively as your normal user (not root). Backups include dotfiles, ssh, brew inventory, editor settings, and DB dumps (best-effort).
# Copyright © 2025 Devin B. Royal. All Rights Reserved.

set -euo pipefail
IFS=$'\n\t'

# Defaults
BACKUP_ROOT="${META_BACKUPS_DIR:-$HOME/MetaBackups}"
WORK_PREFIX="_backup_work"
TS="$(date +%Y%m%d_%H%M%S)"
ARCHIVE_BASE="meta_backup_${TS}"
ARCHIVE_NAME="${ARCHIVE_BASE}.tar.gz"
TMP_DIR="$BACKUP_ROOT/${WORK_PREFIX}_${TS}"
LOG_DIR="$TMP_DIR/logs"
GPG_MODE=false
AGE_MODE=false
CLEAN_DAYS=30
EXCLUDE_FILE_LIST=("$HOME/Library" "/Volumes")

mkdir -p "$BACKUP_ROOT"
mkdir -p "$TMP_DIR"
mkdir -p "$LOG_DIR"

log() { printf "%s %s\n" "$(date '+%F %T')" "$*" | tee -a "$LOG_DIR/backup.log"; }
warn() { printf "%s WARNING: %s\n" "$(date '+%F %T')" "$*" | tee -a "$LOG_DIR/backup.log" >&2; }

usage() {
  cat <<EOF
Usage: $0 [options]
 -b            create backup
 -d DIR        destination directory for backups (default: $BACKUP_ROOT)
 -g            encrypt with GPG (pubkey preferred)
 -a            encrypt with age
 -l            list existing backups
 -r FILE       restore using meta_restore.sh (safe, prompts)
 -c DAYS       cleanup backups older than DAYS
 -e PATH       extra path to include in backup (repeatable)
 -x PATH       path to exclude (repeatable)
 -h            show this help
EOF
  exit 1
}

# parse args
INCLUDE_EXTRA=()
EXCLUDE_PATHS=()
ACTION=""
while getopts "bd:galr:c:e:x:h" opt; do
  case $opt in
    b) ACTION="backup" ;;
    d) BACKUP_ROOT="$OPTARG"; mkdir -p "$BACKUP_ROOT" ;;
    g) GPG_MODE=true ;;
    a) AGE_MODE=true ;;
    l) ACTION="list" ;;
    r) ACTION="restore"; RESTORE_FILE="$OPTARG" ;;
    c) ACTION="cleanup"; CLEAN_DAYS="$OPTARG" ;;
    e) INCLUDE_EXTRA+=("$OPTARG") ;;
    x) EXCLUDE_PATHS+=("$OPTARG") ;;
    h|*) usage ;;
  esac
done

# helper: compute sha256
sha256() {
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print $1}'
  elif command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    echo "unsupported" 
  fi
}

# create manifest of what we will include
gather_manifest() {
  mkdir -p "$TMP_DIR/manifest"
  echo "Timestamp: $TS" > "$TMP_DIR/manifest/MANIFEST.txt"
  echo "User: $(whoami)" >> "$TMP_DIR/manifest/MANIFEST.txt"
  echo "Host: $(hostname -f 2>/dev/null || hostname)" >> "$TMP_DIR/manifest/MANIFEST.txt"
  echo >> "$TMP_DIR/manifest/MANIFEST.txt"
  echo "Included paths:" >> "$TMP_DIR/manifest/MANIFEST.txt"
  # default items
  local defaults=( "$HOME/.ssh" "$HOME/.zshrc" "$HOME/.bashrc" "$HOME/.profile" "$HOME/.gitconfig" "$HOME/Projects" )
  for p in "${defaults[@]}"; do
    if [[ -e "$p" ]]; then
      echo "$p" >> "$TMP_DIR/manifest/MANIFEST.txt"
    fi
  done
  for p in "${INCLUDE_EXTRA[@]}"; do
    [[ -e "$p" ]] && echo "$p" >> "$TMP_DIR/manifest/MANIFEST.txt"
  done
  echo >> "$TMP_DIR/manifest/MANIFEST.txt"
  echo "Excludes:" >> "$TMP_DIR/manifest/MANIFEST.txt"
  for p in "${EXCLUDE_PATHS[@]}"; do
    echo "$p" >> "$TMP_DIR/manifest/MANIFEST.txt"
  done

  # brew inventory
  if command -v brew >/dev/null 2>&1; then
    brew list --formula --versions > "$TMP_DIR/manifest/brew_formulae.txt" 2>/dev/null || true
    brew list --cask --versions > "$TMP_DIR/manifest/brew_casks.txt" 2>/dev/null || true
    brew bundle dump --file="$TMP_DIR/manifest/Brewfile" --force >/dev/null 2>&1 || true
  fi

  # VS Code extensions
  if command -v code >/dev/null 2>&1; then
    code --list-extensions > "$TMP_DIR/manifest/vscode_extensions.txt" 2>/dev/null || true
  fi

  # python / npm inventories
  if command -v pip3 >/dev/null 2>&1; then
    pip3 freeze > "$TMP_DIR/manifest/pip_freeze.txt" 2>/dev/null || true
  fi
  if command -v npm >/dev/null 2>&1; then
    npm ls -g --depth=0 > "$TMP_DIR/manifest/npm_global.txt" 2>/dev/null || true
  fi
}

# DB dumps (best-effort, skip if not installed)
dump_databases() {
  mkdir -p "$TMP_DIR/db"
  if command -v pg_dumpall >/dev/null 2>&1; then
    logmsg="Dumping postgres (pg_dumpall)"
    logmsg && pg_dumpall > "$TMP_DIR/db/postgres_all.sql" 2>"$LOG_DIR/db_pg.log" || warn "Postgres dump may have failed (see $LOG_DIR/db_pg.log)"
  fi
  if command -v mysqldump >/dev/null 2>&1; then
    mysqldump --all-databases --single-transaction --quick --lock-tables=false > "$TMP_DIR/db/mysql_all.sql" 2>"$LOG_DIR/db_mysql.log" || warn "MySQL dump may have failed"
  fi
  if command -v redis-cli >/dev/null 2>&1; then
    redis-cli --rdb "$TMP_DIR/db/redis.rdb" 2>"$LOG_DIR/db_redis.log" || warn "Redis dump may have failed"
  fi
}

encrypt_archive_gpg() {
  local file="$1"
  # prefer user's default pubkey
  if ! command -v gpg >/dev/null 2>&1; then
    warn "gpg not installed; skipping gpg encryption"
    return 1
  fi
  # choose first pub key ID if present
  local pubkey
  pubkey="$(gpg --with-colons --list-keys 2>/dev/null | awk -F: '/^pub/ {print $5; exit}') || true"
  if [[ -n "$pubkey" ]]; then
    gpg --yes --batch -e -r "$pubkey" -o "${file}.gpg" "$file"
    sha256 "${file}.gpg" > "${file}.gpg.sha256"
    echo "${file}.gpg"
    return 0
  else
    warn "No public GPG key found; cannot do pubkey encryption"
    return 2
  fi
}

encrypt_archive_age() {
  local file="$1"
  if ! command -v age >/dev/null 2>&1; then
    warn "age not installed; skipping age encryption"
    return 1
  fi
  # if AGE_RECIPIENT env var set use it, otherwise expect ~/.age/pubkey.txt
  if [[ -n "${AGE_RECIPIENT:-}" ]]; then
    age -o "${file}.age" -r "$AGE_RECIPIENT" "$file"
    sha256 "${file}.age" > "${file}.age.sha256"
    echo "${file}.age"
    return 0
  elif [[ -f "$HOME/.age/pubkey" ]]; then
    age -o "${file}.age" -r "$(cat "$HOME/.age/pubkey")" "$file"
    sha256 "${file}.age" > "${file}.age.sha256"
    echo "${file}.age"
    return 0
  else
    warn "No age recipient found; create ~/.age/pubkey or set AGE_RECIPIENT"
    return 2
  fi
}

do_backup() {
  logmsg() { logmsg="$1"; logmsg; }
  logmsg "Starting backup to $BACKUP_ROOT at $TS"
  gather_manifest

  # copy key items (dotfiles, ssh)
  mkdir -p "$TMP_DIR/home_snapshot"
  local items=( "$HOME/.ssh" "$HOME/.zshrc" "$HOME/.bashrc" "$HOME/.gitconfig" "$HOME/Projects" "$HOME/.config" )
  for it in "${items[@]}" "${INCLUDE_EXTRA[@]}"; do
    if [[ -e "$it" ]]; then
      rsync -a --exclude-from=/dev/null "$it" "$TMP_DIR/home_snapshot/" || warn "rsync failed for $it"
    fi
  done

  # brew cellar is big; instead we include Brewfile and inventory
  if command -v brew >/dev/null 2>&1; then
    brew bundle dump --file="$TMP_DIR/manifest/Brewfile" --force >/dev/null 2>&1 || true
  fi

  # database dumps (best-effort)
  dump_databases

  # create archive with exclusions (explicitly avoid mounting points & large caches)
  local TAR_EXCLUDES=()
  for ex in "${EXCLUDE_PATHS[@]}" "${EXCLUDE_FILE_LIST[@]}"; do
    TAR_EXCLUDES+=( --exclude="$ex" )
  done

  pushd "$TMP_DIR" >/dev/null
  tar -czf "$BACKUP_ROOT/$ARCHIVE_NAME" "${TAR_EXCLUDES[@]}" . || { warn "tar failed"; popd >/dev/null; return 1; }
  popd >/dev/null

  # checksum
  local checksum_val
  checksum_val="$(sha256 "$BACKUP_ROOT/$ARCHIVE_NAME")"
  echo "$checksum_val  $ARCHIVE_NAME" > "$BACKUP_ROOT/${ARCHIVE_NAME}.sha256"

  # encryption
  if [[ "$GPG_MODE" == "true" || "$GPG_MODE" == "1" ]]; then
    encrypt_archive_gpg "$BACKUP_ROOT/$ARCHIVE_NAME" >/dev/null 2>&1 || warn "gpg encryption failed"
  fi
  if [[ "$AGE_MODE" == "true" || "$AGE_MODE" == "1" ]]; then
    encrypt_archive_age "$BACKUP_ROOT/$ARCHIVE_NAME" >/dev/null 2>&1 || warn "age encryption failed"
  fi

  # finalize
  log "Backup created: $BACKUP_ROOT/$ARCHIVE_NAME"
  ls -lh "$BACKUP_ROOT/" | tail -n 20
  # cleanup tmp
  rm -rf "$TMP_DIR"
}

do_list() {
  echo "Backups in $BACKUP_ROOT:"
  ls -lh "$BACKUP_ROOT" || true
}

do_cleanup() {
  local days="$CLEAN_DAYS"
  echo "Removing backups older than $days days in $BACKUP_ROOT"
  find "$BACKUP_ROOT" -maxdepth 1 -type f -mtime +"$days" -print -delete || true
  echo "Cleanup done."
}

# Dispatch actions
case "${ACTION:-}" in
  backup)
    # set flags exported by getopts
    # getopts sets GPG_MODE/AGE_MODE as booleans earlier
    # But ensure boolean interpretation
    [[ "$GPG_MODE" == "true" ]] && GPG_MODE=1 || true
    [[ "$AGE_MODE" == "true" ]] && AGE_MODE=1 || true
    do_backup
    ;;
  list)
    do_list
    ;;
  restore)
    if [[ -z "${RESTORE_FILE:-}" ]]; then
      echo "Specify file with -r"
      exit 1
    fi
    # hand off to meta_restore.sh if exists, else do basic extraction prompt
    if [[ -x "$(dirname "$0")/meta_restore.sh" ]]; then
      "$(dirname "$0")/meta_restore.sh" -f "$RESTORE_FILE"
    else
      echo "meta_restore.sh not found; extracting archive to $HOME/Restore_$TS (will not overwrite without prompt)"
      mkdir -p "$HOME/Restore_$TS"
      tar -xzf "$RESTORE_FILE" -C "$HOME/Restore_$TS"
      echo "Restore archive extracted to $HOME/Restore_$TS"
    fi
    ;;
  cleanup)
    do_cleanup
    ;;
  *)
    usage
    ;;
esac

# End of meta_backup.sh
