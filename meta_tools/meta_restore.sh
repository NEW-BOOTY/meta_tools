#!/usr/bin/env bash
# meta_restore.sh
# Safe restore for archives produced by meta_backup.sh
# Usage:
#   ./meta_restore.sh -f path/to/archive.tar.gz[.gpg|.age]
#   ./meta_restore.sh -l                 # list possible archives in ~/MetaBackups
# Notes:
#   - This script is interactive and will prompt before overwriting files or restoring DBs.
#   - If archive is encrypted (gpg/age) it will attempt to decrypt (GPG must be available to decrypt).
#   - Run as normal user (restores into $HOME). Database restores may require DB admin access.
# Copyright © 2025 Devin B. Royal. All Rights Reserved.

set -euo pipefail
IFS=$'\n\t'

BACKUP_ROOT="${META_BACKUPS_DIR:-$HOME/MetaBackups}"
TEMP_DIR="/tmp/meta_restore_$(date +%s)"
mkdir -p "$TEMP_DIR"
LOG="$TEMP_DIR/restore.log"

log() { printf "%s %s\n" "$(date '+%F %T')" "$*" | tee -a "$LOG"; }
warn() { printf "%s WARNING: %s\n" "$(date '+%F %T')" "$*" | tee -a "$LOG" >&2; }

usage() {
  cat <<EOF
Usage: $0 -f archive.tar.gz[.gpg|.age]  # restore
       $0 -l                           # list archives
       $0 -h
EOF
  exit 1
}

ACTION=""
ARCHIVE=""
while getopts "f:lh" opt; do
  case $opt in
    f) ACTION="restore"; ARCHIVE="$OPTARG" ;;
    l) ACTION="list" ;;
    h) usage ;;
    *) usage ;;
  esac
done

list_archives() {
  echo "Archives in $BACKUP_ROOT:"
  ls -lh "$BACKUP_ROOT" | sed -n '1,200p'
}

decrypt_if_needed() {
  local file="$1"
  local out="$2"
  if [[ "$file" == *.gpg ]]; then
    if ! command -v gpg >/dev/null 2>&1; then
      warn "gpg not available to decrypt $file"
      return 1
    fi
    gpg --yes --batch -o "$out" -d "$file"
    return $?
  elif [[ "$file" == *.age ]]; then
    if ! command -v age >/dev/null 2>&1; then
      warn "age not available to decrypt $file"
      return 1
    fi
    age -d -i "$HOME/.age/key.txt" -o "$out" "$file" 2>/dev/null || age -d -o "$out" "$file"
    return $?
  else
    # not encrypted
    cp "$file" "$out"
    return 0
  fi
}

confirm() {
  local prompt="$1"
  if [[ "${FORCE:-}" == "1" ]]; then
    return 0
  fi
  read -rp "$prompt [y/N]: " ans
  [[ "${ans:-}" =~ ^[Yy]$ ]]
}

restore_flow() {
  local file="$1"
  mkdir -p "$TEMP_DIR"
  local working="$TEMP_DIR/archive.tar.gz"
  log "Preparing to restore $file -> working copy $working"
  decrypt_if_needed "$file" "$working" || { warn "Decryption failed or unsupported; aborting"; return 1; }

  # Extract to temp location first
  mkdir -p "$TEMP_DIR/extract"
  tar -xzf "$working" -C "$TEMP_DIR/extract" || { warn "Extraction failed"; return 1; }

  # Show manifest if available
  if [[ -f "$TEMP_DIR/extract/manifest/MANIFEST.txt" ]]; then
    echo "Found manifest:"
    sed -n '1,200p' "$TEMP_DIR/extract/manifest/MANIFEST.txt"
  fi

  # Ask user which top-level folders to restore
  echo "Top-level contents:"
  find "$TEMP_DIR/extract" -mindepth 1 -maxdepth 2 -type d -printf "%P\n" || true
  echo "Common items: home_snapshot/  manifest/  db/"
  while true; do
    read -rp "Restore all contents to your home dir? This may overwrite files. (y=all, p=pick, n=cancel): " opt
    case "$opt" in
      y|Y)
        log "Restoring all contents to $HOME (non-db items)"
        # copy contents of home_snapshot into $HOME with rsync (preserve but do not overwrite without prompt)
        if [[ -d "$TEMP_DIR/extract/home_snapshot" ]]; then
          rsync -avh --backup --suffix='.meta_backup_bak' "$TEMP_DIR/extract/home_snapshot/" "$HOME/" || warn "rsync warnings"
        else
          warn "No home_snapshot/ found in archive"
        fi
        # DBs: ask for each
        if [[ -d "$TEMP_DIR/extract/db" ]]; then
          for dbfile in "$TEMP_DIR/extract/db/"*; do
            [[ -f "$dbfile" ]] || continue
            case "$dbfile" in
              *.sql)
                if confirm "Restore SQL file $dbfile to local DB (requires DB client and may overwrite)?"; then
                  if command -v psql >/dev/null 2>&1 && [[ "$dbfile" == *postgres* || "$(head -n1 "$dbfile")" == *Postgres* ]]; then
                    psql -f "$dbfile" || warn "psql restore failed"
                  else
                    mysql < "$dbfile" || warn "mysql restore failed"
                  fi
                fi
                ;;
              *.rdb)
                warn "Redis RDB restore requires manual copy to redis dir and restart (see README)"
                ;;
              *)
                warn "Unknown DB artifact: $dbfile"
                ;;
            esac
          done
        fi
        break
        ;;
      p|P)
        echo "Enter relative dir (e.g. home_snapshot, manifest) to restore, 'done' to finish"
        while read -rp "pick> " sel; do
          [[ "$sel" == done ]] && break
          if [[ -d "$TEMP_DIR/extract/$sel" ]]; then
            rsync -avh --backup --suffix='.meta_backup_bak' "$TEMP_DIR/extract/$sel/" "$HOME/$sel" || warn "rsync failed for $sel"
          else
            echo "Not found: $sel"
          fi
        done
        break
        ;;
      n|N)
        log "Restore cancelled"
        return 0
        ;;
      *) echo "invalid" ;;
    esac
  done

  log "Restore completed. Check $LOG for details."
  return 0
}

case "${ACTION:-}" in
  list) list_archives ;; 
  restore)
    if [[ -z "$ARCHIVE" ]]; then
      echo "Provide archive with -f"
      exit 1
    fi
    # expand relative path
    if [[ ! -f "$ARCHIVE" ]]; then
      warn "Archive $ARCHIVE not found; trying inside $BACKUP_ROOT"
      if [[ -f "$BACKUP_ROOT/$ARCHIVE" ]]; then
        ARCHIVE="$BACKUP_ROOT/$ARCHIVE"
      else
        echo "Archive not found. Exiting."
        exit 1
      fi
    fi
    restore_flow "$ARCHIVE"
    ;;
  *)
    usage ;;
esac

# cleanup temporal files is handled by system; explicit removal:
rm -rf "$TEMP_DIR" || true

# End of meta_restore.sh
