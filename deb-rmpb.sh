#!/bin/bash
# =============================================================================
# Redprint - Delete Pterodactyl & Blueprint  (Debian / Ubuntu)
# =============================================================================
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib-common.sh
source "${SCRIPT_DIR}/lib-common.sh" 2>/dev/null || true

trap 'stop_spinner; log_error "Script failed on line ${LINENO}."; exit 1' ERR

# ── Root check ────────────────────────────────────────────────────────────────
(( $(id -u) == 0 )) || die "This script must be run as root."

# ── Warning & confirmation ────────────────────────────────────────────────────
echo
log_warn "═══════════════════════════════════════════════════════════"
log_warn " DANGER: This will PERMANENTLY delete Pterodactyl and"
log_warn " Blueprint. There is NO way to recover data afterwards."
log_warn "═══════════════════════════════════════════════════════════"
echo
confirm "Are you absolutely sure you want to continue?" \
    || { log_info "Aborted."; exit 0; }

# ── Get panel path ────────────────────────────────────────────────────────────
prompt_panel_dir

# ── Remove panel directory ────────────────────────────────────────────────────
log_info "Removing panel directory: ${PTERO_PANEL}"
start_spinner "Deleting panel files"
rm -rf "$PTERO_PANEL" \
    || { stop_spinner; die "Failed to remove panel directory: ${PTERO_PANEL}"; }
stop_spinner
log_success "Panel directory removed."

# ── Remove pteroq systemd service ────────────────────────────────────────────
PTEROQ_SERVICE="/etc/systemd/system/pteroq.service"
if [[ -f "$PTEROQ_SERVICE" ]]; then
    log_info "Stopping and removing pteroq service..."
    systemctl stop pteroq.service   2>/dev/null || log_warn "pteroq was not running."
    systemctl disable pteroq.service 2>/dev/null || true
    rm -f "$PTEROQ_SERVICE" \
        || log_warn "Could not remove ${PTEROQ_SERVICE} — continuing."
    systemctl daemon-reload 2>/dev/null || true
    log_success "pteroq service removed."
else
    log_warn "pteroq service file not found — skipping."
fi

# ── Remove nginx symlink / config ────────────────────────────────────────────
NGINX_ENABLED="/etc/nginx/sites-enabled/pterodactyl.conf"
NGINX_AVAILABLE="/etc/nginx/sites-available/pterodactyl.conf"

for conf in "$NGINX_ENABLED" "$NGINX_AVAILABLE"; do
    if [[ -e "$conf" ]]; then
        log_info "Removing nginx config: ${conf}"
        rm -f "$conf" \
            || log_warn "Could not remove ${conf} — continuing."
        log_success "Removed: ${conf}"
    else
        log_warn "Not found — skipping: ${conf}"
    fi
done

# ── Optional: remove nginx ────────────────────────────────────────────────────
echo
if confirm "Remove nginx from the system?"; then
    log_info "Stopping nginx..."
    systemctl stop nginx 2>/dev/null || log_warn "nginx was not running."

    start_spinner "Removing nginx"
    apt-get purge -y nginx nginx-common &>/dev/null \
        || { stop_spinner; die "Failed to purge nginx via apt-get."; }
    apt-get autoremove -y &>/dev/null \
        || { stop_spinner; log_warn "apt autoremove encountered an issue — continuing."; }
    stop_spinner
    log_success "Nginx removed."
else
    log_info "Skipping nginx removal."
fi

# ── Drop database & user ──────────────────────────────────────────────────────
echo
log_info "Dropping the Pterodactyl database and MySQL user."
log_warn "You will be prompted for your MySQL root password."
mysql -u root -p \
    -e "SHOW DATABASES;
        DROP DATABASE IF EXISTS panel;
        SELECT User, Host FROM mysql.user;
        DROP USER IF EXISTS 'pterodactyl'@'127.0.0.1';" \
    || die "MySQL commands failed. Check your root password and MySQL status."
log_success "Database and user dropped."

log_success "Uninstallation complete."
print_outro
