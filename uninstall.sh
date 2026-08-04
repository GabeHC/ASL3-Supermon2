#!/usr/bin/env bash
set -euo pipefail

PROJECT_NAME="ASL3-Supermon2"
STATE_FILE="/var/lib/asl3-supermon2/install.meta"
BACKUP_DIR="/var/backups/asl3-supermon2"
APACHE_CONF_NAME="asl3-supermon2"
APACHE_CONF_FILE="/etc/apache2/conf-available/$APACHE_CONF_NAME.conf"

log() {
    printf '[%s] %s\n' "$PROJECT_NAME" "$*"
}

die() {
    printf '[%s] ERROR: %s\n' "$PROJECT_NAME" "$*" >&2
    exit 1
}

require_root() {
    if [ "${EUID}" -ne 0 ]; then
        die "Run as root (example: sudo bash uninstall.sh)"
    fi
}

load_state() {
    if [ ! -f "$STATE_FILE" ]; then
        return 1
    fi

    # shellcheck disable=SC1090
    source "$STATE_FILE"
    return 0
}

find_latest_backup() {
    ls -1t "$BACKUP_DIR"/supermon2-*.tar.gz 2>/dev/null | head -n1 || true
}

restore_backup() {
    local backup_file="$1"
    local install_dir="$2"

    [ -f "$backup_file" ] || die "Backup file not found: $backup_file"
    [ -n "$install_dir" ] || die "Install directory is empty"

    log "Restoring backup: $backup_file"

    local parent_dir base_name
    parent_dir="$(dirname "$install_dir")"
    base_name="$(basename "$install_dir")"

    mkdir -p "$parent_dir"
    rm -rf "$install_dir"

    tar -xzf "$backup_file" -C "$parent_dir"

    if [ ! -d "$parent_dir/$base_name" ]; then
        die "Restore failed: expected directory missing after restore"
    fi
}

remove_apache_alias_config() {
    if command -v a2disconf >/dev/null 2>&1; then
        a2disconf "$APACHE_CONF_NAME" >/dev/null 2>&1 || true
    fi

    rm -f "$APACHE_CONF_FILE"

    if command -v systemctl >/dev/null 2>&1 && systemctl is-active apache2 >/dev/null 2>&1; then
        systemctl reload apache2 || true
        return
    fi

    if command -v service >/dev/null 2>&1; then
        service apache2 reload || true
    fi
}

main() {
    require_root

    local install_dir=""
    local backup_file=""

    if load_state; then
        install_dir="${INSTALL_DIR:-}"
        backup_file="${BACKUP_FILE:-}"
    fi

    if [ -z "$backup_file" ]; then
        backup_file=$(find_latest_backup)
    fi

    if [ -z "$backup_file" ]; then
        die "No backup archive found to restore"
    fi

    if [ -z "$install_dir" ]; then
        # Best effort fallback path when state file is unavailable.
        install_dir="/srv/http/supermon2"
    fi

    restore_backup "$backup_file" "$install_dir"
    remove_apache_alias_config

    log "Uninstall complete. Restored backup to: $install_dir"
}

main "$@"
