#!/bin/bash
#
# meta_all.sh
# Meta Launcher - orchestrates all meta_* scripts with idempotence
#
# Copyright © 2025 Devin B. Royal.
# All Rights Reserved.
#

set -euo pipefail
IFS=$'\n\t'

WORK_DIR="${BASH_SOURCE%/*}"   # directory where this script lives
DONE_DIR="$WORK_DIR/.meta_done"
mkdir -p "$DONE_DIR"

# ---------------------------
# Logging helpers
# ---------------------------
info(){ printf "[INFO] %s\n" "$*"; }
ok(){ printf "[ OK ] %s\n" "$*"; }
warn(){ printf "[WARN] %s\n" "$*" >&2; }

# ---------------------------
# Ensure all scripts are executable
# ---------------------------
make_scripts_executable(){
    info "Ensuring all meta_*.sh scripts are executable..."
    shopt -s nullglob
    scripts=("$WORK_DIR"/meta_*.sh)
    if [[ ${#scripts[@]} -eq 0 ]]; then
        warn "No meta_*.sh scripts found in $WORK_DIR"
        return
    fi
    for s in "${scripts[@]}"; do
        chmod +x "$s" || warn "Failed to chmod +x $s"
        ok "Executable: $s"
    done
}

# ---------------------------
# Run individual scripts with idempotence
# ---------------------------
run_script(){
    local script="$1"
    local basename
    basename=$(basename "$script")
    local done_file="$DONE_DIR/$basename.done"

    if [[ -f "$done_file" ]]; then
        info "Skipping $basename (already completed)."
        return
    fi

    if [[ -f "$script" && -x "$script" ]]; then
        info "Launching $basename..."
        if "$script"; then
            ok "Finished $basename"
            touch "$done_file"
        else
            warn "$basename failed! See output above."
        fi
    else
        warn "Script not found or not executable: $basename"
    fi
}

main(){
    make_scripts_executable

    # Execution order
    run_script "$WORK_DIR/meta_hardener.sh"
    run_script "$WORK_DIR/meta_backup.sh"
    run_script "$WORK_DIR/meta_restore.sh"
    run_script "$WORK_DIR/meta_net_tools.sh"
    run_script "$WORK_DIR/meta_ai_env.sh"
    run_script "$WORK_DIR/meta_cleaner.sh"
    run_script "$WORK_DIR/meta_project.sh"

    ok "All meta scripts executed successfully (idempotent run)."
}

main "$@"
