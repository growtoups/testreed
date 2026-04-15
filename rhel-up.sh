#!/bin/bash
# =============================================================================
# Redprint - Update Pterodactyl & Blueprint  (RHEL / Rocky / AlmaLinux)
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
log_warn "Updating will put Pterodactyl into maintenance mode temporarily."
log_warn "Blueprint extensions WILL need to be reinstalled after this update."
echo
confirm "Are you sure you want to continue?" || { log_info "Aborted."; exit 0; }

# ── Get panel path ────────────────────────────────────────────────────────────
prompt_panel_dir

# ── Enter maintenance mode ────────────────────────────────────────────────────
cd "$PTERO_PANEL" || die "Cannot change to panel directory: ${PTERO_PANEL}"

log_info "Putting panel into maintenance mode..."
php artisan down || die "php artisan down failed."
log_success "Panel is in maintenance mode."

# ── Download latest panel ─────────────────────────────────────────────────────
log_info "Downloading latest Pterodactyl release..."
curl -fsSL https://github.com/pterodactyl/panel/releases/latest/download/panel.tar.gz \
    | tar -xz \
    || die "Failed to download or extract the Pterodactyl panel tarball."
log_success "Pterodactyl panel downloaded and extracted."

# ── Permissions ───────────────────────────────────────────────────────────────
chmod -R 755 storage/* bootstrap/cache \
    || log_warn "chmod on storage/bootstrap/cache reported an error — continuing."

# ── Update Composer dependencies ──────────────────────────────────────────────
log_info "Updating Composer dependencies..."
start_spinner "Updating dependencies"
composer install --no-dev --optimize-autoloader --quiet \
    || { stop_spinner; die "composer install failed."; }
stop_spinner
log_success "Composer dependencies updated."

# ── Clear caches & migrate ────────────────────────────────────────────────────
log_info "Clearing views and config caches..."
php artisan view:clear   || log_warn "view:clear reported an error."
php artisan config:clear || log_warn "config:clear reported an error."

log_info "Running database migrations..."
php artisan migrate -q --seed --force \
    || die "Database migration failed."
log_success "Database schema updated."

# ── Ownership ─────────────────────────────────────────────────────────────────
log_info "Setting file ownership (nginx)..."
chown -R nginx:nginx "${PTERO_PANEL}"* \
    || log_warn "chown reported an error — check ownership manually."

# ── Restart workers & bring online ───────────────────────────────────────────
log_info "Restarting queue workers..."
php artisan queue:restart || log_warn "queue:restart reported an error."

log_info "Bringing panel back online..."
php artisan up || die "php artisan up failed."
log_success "Panel is back online."

# ── Upgrade Blueprint ─────────────────────────────────────────────────────────
log_info "Upgrading Blueprint..."
blueprint -upgrade remote blueprintframework/fallback \
    || die "blueprint -upgrade failed."
log_success "Blueprint upgraded."

# ── Optional: reinstall extensions ───────────────────────────────────────────
echo
if confirm "Reinstall Blueprint extensions? (breaking changes are possible)"; then

    echo -e "${G}Enter extension names to reinstall, separated by commas (e.g. nebula,slate):${NC}"
    read -r raw_extensions

    [[ -n "$raw_extensions" ]] || { log_warn "No extensions entered. Skipping."; }

    IFS=',' read -ra EXT_ARRAY <<< "$raw_extensions"
    valid_exts=()

    for ext in "${EXT_ARRAY[@]}"; do
        ext="$(echo "$ext" | xargs)"   # trim whitespace
        [[ -z "$ext" ]] && continue

        blueprint_file="${PTERO_PANEL}${ext}.blueprint"
        if [[ -f "$blueprint_file" ]]; then
            valid_exts+=("$ext")
        else
            log_warn "Blueprint file not found for extension '${ext}': ${blueprint_file}"
        fi
    done

    if (( ${#valid_exts[@]} > 0 )); then
        log_info "Reinstalling: ${valid_exts[*]}"
        for ext in "${valid_exts[@]}"; do
            blueprint -install "$ext" \
                || log_warn "Failed to install extension: ${ext} — continuing."
        done
        log_success "Extension reinstall complete."
    else
        log_warn "No valid blueprint files found — skipping extension reinstall."
    fi
else
    log_info "Skipping extension reinstall."
fi

log_success "Update process complete."
print_outro
