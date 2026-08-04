#!/usr/bin/env bash
set -euo pipefail

PROJECT_NAME="ASL3-Supermon2"
DEFAULT_INSTALL_SUBDIR="supermon2"
LEGACY_SUPERMON_SUBDIR="supermon"
DEFAULT_INSTALL_PARENT="/srv/http"
DEFAULT_SM2_SOURCE_URL="https://crompton.com/hamradio/supermon2/supermon2-V2.0.tar"
BACKUP_DIR="/var/backups/asl3-supermon2"
STATE_DIR="/var/lib/asl3-supermon2"
STATE_FILE="$STATE_DIR/install.meta"
APACHE_CONF_NAME="asl3-supermon2"
APACHE_CONF_FILE="/etc/apache2/conf-available/$APACHE_CONF_NAME.conf"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMPDIR_PATH=""

log() {
    printf '[%s] %s\n' "$PROJECT_NAME" "$*" >&2
}

die() {
    printf '[%s] ERROR: %s\n' "$PROJECT_NAME" "$*" >&2
    exit 1
}

cleanup() {
    if [ -n "${TMPDIR_PATH:-}" ] && [ -d "$TMPDIR_PATH" ]; then
        rm -rf "$TMPDIR_PATH"
    fi
}

require_root() {
    if [ "${EUID}" -ne 0 ]; then
        die "Run as root (example: sudo bash install.sh)"
    fi
}

require_command() {
    local cmd="$1"
    command -v "$cmd" >/dev/null 2>&1 || die "Missing required command: $cmd"
}

require_local_assets() {
    [ -f "$SCRIPT_DIR/verify.sh" ] || die "Missing required script: $SCRIPT_DIR/verify.sh"
    [ -d "$SCRIPT_DIR/patches" ] || die "Missing required directory: $SCRIPT_DIR/patches"
    [ -f "$SCRIPT_DIR/assets/djspot-bk.jpg" ] || die "Missing required file: $SCRIPT_DIR/assets/djspot-bk.jpg"
}

detect_debian_version() {
    local version
    if [ -r /etc/os-release ]; then
        version=$(awk -F= '$1=="VERSION_ID" {gsub(/"/, "", $2); print $2}' /etc/os-release)
        printf '%s\n' "$version"
        return 0
    fi
    return 1
}

detect_asl3() {
    if [ ! -f /etc/asterisk/rpt.conf ]; then
        return 1
    fi

    if command -v asterisk >/dev/null 2>&1; then
        if asterisk -rx "core show version" 2>/dev/null | grep -Eiq 'allstar|asl'; then
            return 0
        fi
    fi

    if dpkg -l 2>/dev/null | grep -Eiq '^ii\s+allstar'; then
        return 0
    fi

    # If /etc/asterisk exists with rpt.conf we still treat this as ASL-like.
    return 0
}

detect_php_version() {
    php -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;' 2>/dev/null
}

detect_apache_docroot() {
    local cfg docroot
    for cfg in /etc/apache2/sites-enabled/*.conf /etc/apache2/sites-available/*.conf; do
        [ -f "$cfg" ] || continue
        docroot=$(awk 'tolower($1)=="documentroot" {print $2; exit}' "$cfg" 2>/dev/null || true)
        if [ -n "${docroot:-}" ]; then
            printf '%s\n' "$docroot"
            return 0
        fi
    done

    if [ -d /var/www/html ]; then
        printf '/var/www/html\n'
        return 0
    fi

    return 1
}

download_supermon2() {
    local out_file="$1"
    local selected_url="${SM2_SOURCE_URL:-$DEFAULT_SM2_SOURCE_URL}"

    [ -n "$selected_url" ] || die "No Supermon2 source URL configured. Set SM2_SOURCE_URL to the official Supermon2 archive URL."

    if [ -n "${SM2_SOURCE_URL:-}" ]; then
        log "Downloading Supermon2 from SM2_SOURCE_URL"
    else
        log "Downloading Supermon2 from DEFAULT_SM2_SOURCE_URL"
    fi

    wget -q -O "$out_file" "$selected_url" || die "Failed to download from $selected_url"
    chmod 750 "$out_file" || die "Failed to chmod downloaded file: $out_file"
    printf '%s\n' "$selected_url"
}

extract_archive() {
    local archive="$1"
    local out_dir="$2"
    local run_file
    local dialog_shim_dir

    mkdir -p "$out_dir"
    run_file="$out_dir/supermon2-V2.0.tar"

    cp "$archive" "$run_file" || die "Failed to prepare upstream installer payload"
    chmod 750 "$run_file" || die "Failed to chmod upstream installer payload"

    log "Executing upstream Supermon2 payload script (per official instructions)"
    if [ "${SM2_AUTO_DIALOG:-1}" = "1" ]; then
        dialog_shim_dir="$out_dir/dialog-shim"
        mkdir -p "$dialog_shim_dir"

        cat > "$dialog_shim_dir/dialog" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail

default_item=""
prev=""
for arg in "$@"; do
    if [ "$prev" = "--default-item" ]; then
        default_item="$arg"
        break
    fi
    prev="$arg"
done

mode=""
mode_index=0
idx=0
for arg in "$@"; do
    idx=$((idx + 1))
    case "$arg" in
        --menu|--radiolist|--checklist|--inputbox)
            mode="$arg"
            mode_index=$idx
            break
            ;;
    esac
done

choice=""
if [ -n "$default_item" ]; then
    choice="$default_item"
elif [ "$mode" = "--menu" ] || [ "$mode" = "--radiolist" ] || [ "$mode" = "--checklist" ]; then
    # dialog --menu/--radiolist/--checklist: option token begins after text,height,width,menu-height
    target_index=$((mode_index + 5))
    idx=0
    for arg in "$@"; do
        idx=$((idx + 1))
        if [ "$idx" -eq "$target_index" ]; then
            choice="$arg"
            break
        fi
    done
elif [ "$mode" = "--inputbox" ]; then
    # dialog --inputbox: optional init value is the next token after text,height,width
    target_index=$((mode_index + 4))
    idx=0
    for arg in "$@"; do
        idx=$((idx + 1))
        if [ "$idx" -eq "$target_index" ]; then
            choice="$arg"
            break
        fi
    done
fi

if printf ' %s ' "$*" | grep -Eq ' --(yesno|msgbox|infobox|textbox|tailbox|gauge|pause) '; then
    exit 0
fi

if [ -n "$choice" ]; then
    printf '%s\n' "$choice" >&2
fi

exit 0
EOF
        chmod 755 "$dialog_shim_dir/dialog"
        ln -sf "$dialog_shim_dir/dialog" "$dialog_shim_dir/whiptail"

        (
            cd "$out_dir"
            {
                printf 'y\n'
                printf 'y\n'
            } | env PATH="$dialog_shim_dir:$PATH" bash ./supermon2-V2.0.tar
        ) || die "Upstream Supermon2 payload execution failed"
    else
        (
            cd "$out_dir"
            bash ./supermon2-V2.0.tar
        ) || die "Upstream Supermon2 payload execution failed"
    fi

    return 0
}

locate_source_root() {
    local extracted_root="$1"
    local install_dir="$2"
    local hit

    if [ -f "$extracted_root/index.php" ]; then
        printf '%s\n' "$extracted_root"
        return 0
    fi

    hit=$(find "$extracted_root" -mindepth 1 -maxdepth 2 -type f -name 'index.php' | head -n1 || true)
    if [ -n "$hit" ]; then
        dirname "$hit"
        return 0
    fi

    if [ -f "$install_dir/index.php" ]; then
        printf '%s\n' "$install_dir"
        return 0
    fi

    die "Could not locate Supermon2 source root after extraction."
}

backup_existing_install() {
    local install_dir="$1"
    local backup_file=""

    mkdir -p "$BACKUP_DIR"

    if [ -d "$install_dir" ] && [ "$(find "$install_dir" -mindepth 1 -maxdepth 1 | wc -l)" -gt 0 ]; then
        backup_file="$BACKUP_DIR/supermon2-$(date +%Y%m%d-%H%M%S).tar.gz"
        log "Backing up existing install to: $backup_file"
        tar -C "$(dirname "$install_dir")" -czf "$backup_file" "$(basename "$install_dir")"
    fi

    printf '%s\n' "$backup_file"
}

prepare_install_parent() {
    local install_dir="$1"

    mkdir -p "$(dirname "$install_dir")"
    mkdir -p "$install_dir/user_files"
}

preserve_existing_customizations() {
    local preserve_dir="$1"
    shift

    local install_dir
    local relative_path
    local source_path

    mkdir -p "$preserve_dir"

    for install_dir in "$@"; do
        [ -d "$install_dir" ] || continue

        for relative_path in ".htpasswd"; do
            if [ -f "$install_dir/$relative_path" ] && [ ! -f "$preserve_dir/$relative_path" ]; then
                mkdir -p "$preserve_dir/$(dirname "$relative_path")"
                cp -a "$install_dir/$relative_path" "$preserve_dir/$relative_path"
            fi
        done

        for relative_path in "allmon.ini" "favorites.ini" "global.inc"; do
            source_path=""
            if [ -f "$install_dir/user_files/$relative_path" ]; then
                source_path="$install_dir/user_files/$relative_path"
            elif [ -f "$install_dir/$relative_path" ]; then
                source_path="$install_dir/$relative_path"
            fi

            if [ -n "$source_path" ] && [ ! -f "$preserve_dir/user_files/$relative_path" ]; then
                mkdir -p "$preserve_dir/user_files"
                cp -a "$source_path" "$preserve_dir/user_files/$relative_path"
            fi
        done

        for relative_path in "backgrounds" "images" "images/backgrounds" "imgs" "imgs/backgrounds"; do
            if [ -d "$install_dir/$relative_path" ] && [ ! -d "$preserve_dir/$relative_path" ]; then
                mkdir -p "$preserve_dir/$relative_path"
                cp -a "$install_dir/$relative_path/." "$preserve_dir/$relative_path/"
            fi
        done
    done
}

install_supermon2() {
    local src_dir="$1"
    local install_dir="$2"

    mkdir -p "$install_dir"

    if command -v rsync >/dev/null 2>&1; then
        rsync -a --delete "$src_dir/" "$install_dir/"
    else
        find "$install_dir" -mindepth 1 -maxdepth 1 -exec rm -rf {} +
        cp -a "$src_dir/." "$install_dir/"
    fi
}

restore_preserved_customizations() {
    local preserve_dir="$1"
    local install_dir="$2"
    local relative_path

    [ -d "$preserve_dir" ] || return 0

    for relative_path in ".htpasswd"; do
        if [ -f "$preserve_dir/$relative_path" ]; then
            cp -a "$preserve_dir/$relative_path" "$install_dir/$relative_path"
        fi
    done

    for relative_path in "allmon.ini" "favorites.ini" "global.inc"; do
        if [ -f "$preserve_dir/user_files/$relative_path" ]; then
            mkdir -p "$install_dir/user_files"
            cp -a "$preserve_dir/user_files/$relative_path" "$install_dir/user_files/$relative_path"
        fi
    done

    for relative_path in "backgrounds" "images" "images/backgrounds" "imgs" "imgs/backgrounds"; do
        if [ -d "$preserve_dir/$relative_path" ]; then
            mkdir -p "$install_dir/$relative_path"
            cp -a "$preserve_dir/$relative_path/." "$install_dir/$relative_path/"
        fi
    done
}

apply_compatibility_fixes() {
    local install_dir="$1"
    local ami_file="$install_dir/amifunctions.inc"
    local index_file="$install_dir/index.php"
    local global_inc_file="$install_dir/user_files/global.inc"
    local banner_source_file="$SCRIPT_DIR/assets/djspot-bk.jpg"
    local banner_target_dir="$install_dir/images"

    log "Applying compatibility fixes"

    find "$install_dir" -type f -name '*.php' -exec sed -E -i -f "$SCRIPT_DIR/patches/php8-compat.sed" {} +

    # Supermon2 lookup compatibility: support AMI Action: Command output format on Asterisk 22.
    if [ -f "$ami_file" ]; then
        sed -E -i -f "$SCRIPT_DIR/patches/ami-command-compat.sed" "$ami_file"
    fi

    # Default homepage behavior: open directly to All Nodes when configured.
    if [ -f "$index_file" ]; then
        sed -E -i -f "$SCRIPT_DIR/patches/index-default-allnodes.sed" "$index_file"
    fi

    # DJSpot default banner: copy image and set global.inc background image path.
    mkdir -p "$banner_target_dir"
    cp -f "$banner_source_file" "$banner_target_dir/djspot-bk.jpg"
    if [ -f "$global_inc_file" ]; then
        sed -E -i -f "$SCRIPT_DIR/patches/global-default-djspot-banner.sed" "$global_inc_file"
    fi

    # Convert short open tags to full PHP tags where needed.
    while IFS= read -r -d '' php_file; do
        perl -0777 -i -pe 's/<\?(?!php|=|xml)/<?php /g' "$php_file"
    done < <(find "$install_dir" -type f -name '*.php' -print0)
}

write_apache_alias_config() {
    local install_dir="$1"

    log "Writing Apache alias configuration: $APACHE_CONF_FILE"
    mkdir -p "$(dirname "$APACHE_CONF_FILE")"

    cat > "$APACHE_CONF_FILE" <<EOF
Alias /supermon2 $install_dir

<Directory $install_dir>
    Options FollowSymLinks
    AllowOverride All
    Require all granted
    DirectoryIndex index.php
</Directory>
EOF

    if command -v a2enconf >/dev/null 2>&1; then
        a2enconf "$APACHE_CONF_NAME" >/dev/null 2>&1 || true
    fi
}

reload_apache() {
    if command -v systemctl >/dev/null 2>&1 && systemctl is-active apache2 >/dev/null 2>&1; then
        systemctl reload apache2
        return 0
    fi

    if command -v service >/dev/null 2>&1; then
        service apache2 reload
        return 0
    fi

    return 1
}

fix_permissions() {
    local install_dir="$1"

    log "Fixing filesystem permissions"
    find "$install_dir" -type d -exec chmod 755 {} +
    find "$install_dir" -type f -exec chmod 644 {} +

    if id -u www-data >/dev/null 2>&1; then
        chgrp -R www-data "$install_dir" || true
        chmod -R g+rX "$install_dir"
    fi
}

write_state_file() {
    local install_dir="$1"
    local docroot="$2"
    local php_version="$3"
    local source_url="$4"
    local backup_file="$5"

    mkdir -p "$STATE_DIR"
    {
        printf 'INSTALL_DIR=%q\n' "$install_dir"
        printf 'DOCROOT=%q\n' "$docroot"
        printf 'PHP_VERSION=%q\n' "$php_version"
        printf 'SOURCE_URL=%q\n' "$source_url"
        printf 'BACKUP_FILE=%q\n' "$backup_file"
        printf 'INSTALLED_AT=%q\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    } > "$STATE_FILE"
}

print_summary() {
    local debian_version="$1"
    local php_version="$2"
    local docroot="$3"
    local install_dir="$4"
    local source_url="$5"
    local backup_file="$6"
    local verify_result="$7"

    printf '\nInstallation summary\n'
    printf '  Debian version: %s\n' "$debian_version"
    printf '  PHP version: %s\n' "$php_version"
    printf '  Apache document root: %s\n' "$docroot"
    printf '  Install directory: %s\n' "$install_dir"
    printf '  Source URL: %s\n' "$source_url"
    if [ -n "$backup_file" ]; then
        printf '  Backup file: %s\n' "$backup_file"
    else
        printf '  Backup file: (no previous install detected)\n'
    fi
    printf '  Verification: %s\n\n' "$verify_result"
}

main() {
    require_root
    require_local_assets
    require_command wget
    require_command tar
    require_command awk
    require_command grep
    require_command find
    require_command sed
    require_command perl
    require_command php

    local debian_version
    debian_version=$(detect_debian_version || true)
    [ -n "$debian_version" ] || die "Unable to detect Debian version"

    local asl3_detected="no"
    if detect_asl3; then
        asl3_detected="yes"
    fi

    local php_version
    php_version=$(detect_php_version || true)
    [ -n "$php_version" ] || die "Unable to detect PHP version"

    local docroot
    docroot=$(detect_apache_docroot || true)
    [ -n "$docroot" ] || die "Unable to detect Apache document root"

    local install_dir="${SM2_INSTALL_DIR:-$DEFAULT_INSTALL_PARENT/$DEFAULT_INSTALL_SUBDIR}"

    if [ "${SM2_IGNORE_ENV_CHECK:-0}" != "1" ]; then
        [[ "$debian_version" == 12* ]] || die "Debian 12 is required (detected: $debian_version). Set SM2_IGNORE_ENV_CHECK=1 to bypass."
        [ "$asl3_detected" = "yes" ] || die "AllStarLink 3 was not detected. Set SM2_IGNORE_ENV_CHECK=1 to bypass."
        [[ "$php_version" == 8* ]] || die "PHP 8 is required (detected: $php_version). Set SM2_IGNORE_ENV_CHECK=1 to bypass."
    fi

    log "Debian version: $debian_version"
    log "AllStarLink detection: $asl3_detected"
    log "PHP version: $php_version"
    log "Apache document root: $docroot"
    log "Install directory: $install_dir"

    local archive_file extracted_dir src_dir source_url backup_file existing_install_dir legacy_install_dir legacy_supermon_dir preserve_dir verify_result
    TMPDIR_PATH=$(mktemp -d /root/asl3-supermon2.XXXXXX)
    trap cleanup EXIT

    archive_file="$TMPDIR_PATH/supermon2.archive"
    extracted_dir="$TMPDIR_PATH/extracted"
    preserve_dir="$TMPDIR_PATH/preserve"

    legacy_install_dir="$docroot/$DEFAULT_INSTALL_SUBDIR"
    legacy_supermon_dir="$docroot/$LEGACY_SUPERMON_SUBDIR"
    existing_install_dir="$install_dir"
    if [ ! -d "$existing_install_dir" ] && [ -d "$legacy_install_dir" ]; then
        existing_install_dir="$legacy_install_dir"
    fi

    source_url=$(download_supermon2 "$archive_file")
    backup_file=$(backup_existing_install "$existing_install_dir")
    preserve_existing_customizations "$preserve_dir" "$legacy_supermon_dir" "$existing_install_dir" "$legacy_install_dir"
    prepare_install_parent "$install_dir"
    extract_archive "$archive_file" "$extracted_dir"
    src_dir=$(locate_source_root "$extracted_dir" "$install_dir")

    if [ "$src_dir" != "$install_dir" ]; then
        install_supermon2 "$src_dir" "$install_dir"
    fi
    restore_preserved_customizations "$preserve_dir" "$install_dir"
    apply_compatibility_fixes "$install_dir"
    fix_permissions "$install_dir"
    write_apache_alias_config "$install_dir"
    reload_apache || log "Apache reload was not completed automatically"

    if bash "$SCRIPT_DIR/verify.sh" --install-dir "$install_dir"; then
        verify_result="PASS"
    else
        verify_result="FAIL"
    fi

    write_state_file "$install_dir" "$docroot" "$php_version" "$source_url" "$backup_file"
    print_summary "$debian_version" "$php_version" "$docroot" "$install_dir" "$source_url" "$backup_file" "$verify_result"

    if [ "$verify_result" != "PASS" ]; then
        die "Installation completed, but verification failed. Review output above."
    fi

    log "Install completed successfully"
}

main "$@"
