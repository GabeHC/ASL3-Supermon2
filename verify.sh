#!/usr/bin/env bash
set -euo pipefail

PROJECT_NAME="ASL3-Supermon2"
DEFAULT_INSTALL_SUBDIR="supermon2"
DEFAULT_INSTALL_DIR="/srv/http/$DEFAULT_INSTALL_SUBDIR"
APACHE_CONF_FILE="/etc/apache2/conf-available/asl3-supermon2.conf"

PASS_COUNT=0
FAIL_COUNT=0
SKIP_COUNT=0

log() {
    printf '[%s] %s\n' "$PROJECT_NAME" "$*"
}

pass() {
    PASS_COUNT=$((PASS_COUNT + 1))
    printf 'PASS: %s\n' "$1"
}

fail() {
    FAIL_COUNT=$((FAIL_COUNT + 1))
    printf 'FAIL: %s\n' "$1"
}

skip() {
    SKIP_COUNT=$((SKIP_COUNT + 1))
    printf 'SKIP: %s\n' "$1"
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

check_php_syntax() {
    local install_dir="$1"
    local php_bin

    if ! command -v php >/dev/null 2>&1; then
        fail "PHP CLI is not installed"
        return
    fi

    php_bin=$(command -v php)

    if ! find "$install_dir" -type f -name '*.php' | grep -q .; then
        fail "No PHP files found in $install_dir"
        return
    fi

    local syntax_failed=0
    while IFS= read -r php_file; do
        if ! "$php_bin" -l "$php_file" >/dev/null 2>&1; then
            syntax_failed=1
            printf '  Syntax error: %s\n' "$php_file"
        fi
    done < <(find "$install_dir" -type f -name '*.php' | sort)

    if [ "$syntax_failed" -eq 0 ]; then
        pass "PHP syntax check"
    else
        fail "PHP syntax check"
    fi
}

check_required_files() {
    local install_dir="$1"
    local missing=0
    local required

    for required in index.php; do
        if [ ! -f "$install_dir/$required" ]; then
            missing=1
            printf '  Missing file: %s\n' "$install_dir/$required"
        fi
    done

    if [ "$missing" -eq 0 ]; then
        pass "Required files"
    else
        fail "Required files"
    fi
}

check_apache_config() {
    local install_dir="$1"
    local docroot="$2"

    if ! command -v apachectl >/dev/null 2>&1; then
        fail "apachectl not found"
        return
    fi

    if apachectl -t >/dev/null 2>&1; then
        pass "Apache configuration syntax"
    else
        fail "Apache configuration syntax"
    fi

    if [ -d "$docroot" ]; then
        pass "Apache document root exists ($docroot)"
    else
        fail "Apache document root missing ($docroot)"
    fi

    if grep -Rqs -- "$install_dir" /etc/apache2/sites-enabled /etc/apache2/conf-enabled /etc/apache2/conf-available 2>/dev/null; then
        pass "Apache references install path ($install_dir)"
    else
        fail "Apache does not reference install path ($install_dir)"
    fi

    if grep -Eq "^[[:space:]]*Alias[[:space:]]+/supermon2[[:space:]]+$install_dir/?[[:space:]]*$" "$APACHE_CONF_FILE" 2>/dev/null; then
        pass "Apache alias points /supermon2 to $install_dir"
    else
        fail "Apache alias for /supermon2 is missing or incorrect"
    fi

    if grep -Eq '^[[:space:]]*DirectoryIndex[[:space:]]+index\.php([[:space:]]|$)' "$APACHE_CONF_FILE" 2>/dev/null; then
        pass "Apache DirectoryIndex includes index.php"
    else
        fail "Apache DirectoryIndex is not set to index.php"
    fi
}

check_permissions() {
    local install_dir="$1"
    local bad_file bad_dir

    bad_file=$(find "$install_dir" -type f ! -perm -o+r | head -n1 || true)
    bad_dir=$(find "$install_dir" -type d ! -perm -o+rx | head -n1 || true)

    if [ -n "$bad_file" ]; then
        fail "File is not world-readable: $bad_file"
    elif [ -n "$bad_dir" ]; then
        fail "Directory is not world-executable/readable: $bad_dir"
    else
        pass "Filesystem permissions are web-readable"
    fi
}

check_ami_config() {
    local manager_conf=/etc/asterisk/manager.conf

    if [ ! -f "$manager_conf" ]; then
        skip "AMI configuration not found ($manager_conf)"
        return
    fi

    if ! grep -Eiq '^[[:space:]]*enabled[[:space:]]*=[[:space:]]*yes' "$manager_conf"; then
        skip "AMI is present but not enabled"
        return
    fi

    if awk '
        /^\[.*\]/ {
            section = $0
            gsub(/^\[/, "", section)
            gsub(/\]$/, "", section)
            next
        }
        tolower($1) ~ /^secret$/ && section != "general" { found = 1 }
        END { exit(found ? 0 : 1) }
    ' "$manager_conf"; then
        pass "AMI appears configured with at least one user"
    else
        fail "AMI enabled, but no AMI user with a secret was detected"
    fi
}

INSTALL_DIR=""
if [ "${1:-}" = "--install-dir" ] && [ -n "${2:-}" ]; then
    INSTALL_DIR="$2"
else
    DOCROOT=$(detect_apache_docroot || true)
    if [ -z "${DOCROOT:-}" ]; then
        DOCROOT="/var/www/html"
    fi
    INSTALL_DIR="$DEFAULT_INSTALL_DIR"
fi

if [ ! -d "$INSTALL_DIR" ]; then
    log "Install directory not found: $INSTALL_DIR"
    exit 1
fi

DOCROOT=$(detect_apache_docroot || true)
if [ -z "${DOCROOT:-}" ]; then
    DOCROOT="/var/www/html"
fi

log "Verifying Supermon2 installation at: $INSTALL_DIR"

check_php_syntax "$INSTALL_DIR"
check_required_files "$INSTALL_DIR"
check_apache_config "$INSTALL_DIR" "$DOCROOT"
check_permissions "$INSTALL_DIR"
check_ami_config

printf '\nSummary: %s pass, %s fail, %s skip\n' "$PASS_COUNT" "$FAIL_COUNT" "$SKIP_COUNT"

if [ "$FAIL_COUNT" -gt 0 ]; then
    exit 1
fi

exit 0
