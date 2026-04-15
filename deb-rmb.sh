#!/bin/bash
# =============================================================================
# Redprint - Remove Blueprint Only  (Debian / Ubuntu)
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
log_warn "This will remove Blueprint and its components:"
log_warn "  • .blueprint/  • app/  • public/  • resources/  • routes/  • blueprint.sh"
log_warn "The latest clean Pterodactyl panel will be re-downloaded in their place."
echo
confirm "Are you sure you want to continue?" || { log_info "Aborted."; exit 0; }

# ── Get panel path ────────────────────────────────────────────────────────────
prompt_panel_dir

# ── Files to remove ───────────────────────────────────────────────────────────
FILES_TO_DELETE=(
    ".blueprint/"
    "app/"
    "public/"
    "resources/"
    "routes/"
    "blueprint.sh"
)

# ── Enter maintenance mode ────────────────────────────────────────────────────
ORIG_DIR="$(pwd)"
cd "$PTERO_PANEL" || die "Cannot change to panel directory: ${PTERO_PANEL}"

log_info "Putting panel into maintenance mode..."
php artisan down || die "php artisan down failed."
log_success "Panel is now in maintenance mode."

# ── Delete Blueprint files ────────────────────────────────────────────────────
log_info "Removing Blueprint files..."
for f in "${FILES_TO_DELETE[@]}"; do
    if [[ -e "$f" ]]; then
        rm -rf "$f" && log_success "Deleted: ${f}" \
            || log_warn "Could not delete: ${f} — continuing."
    else
        log_warn "Not found (skipping): ${f}"
    fi
done

# ── Re-download clean Pterodactyl panel ───────────────────────────────────────
log_info "Downloading latest clean Pterodactyl panel..."
curl -fsSL https://github.com/pterodactyl/panel/releases/latest/download/panel.tar.gz \
    | tar -xz \
    || die "Failed to download or extract the Pterodactyl panel tarball."
rm -f panel.tar.gz
log_success "Pterodactyl panel extracted."

# ── Permissions ───────────────────────────────────────────────────────────────
chmod -R 755 storage/* bootstrap/cache \
    || log_warn "chmod on storage/bootstrap/cache reported an error — continuing."

# ── Clear caches ─────────────────────────────────────────────────────────────
log_info "Clearing Laravel caches..."
php artisan view:clear   || log_warn "view:clear reported an error."
php artisan config:clear || log_warn "config:clear reported an error."

# ── Optional DB migration ────────────────────────────────────────────────────
echo
if confirm "Update database schema to the latest Pterodactyl version?"; then
    log_info "Running database migrations..."
    php artisan migrate -q --seed --force \
        || die "Database migration failed."
    log_success "Database schema updated."
else
    log_info "Skipping database migration."
fi

# ── Ownership & restart ───────────────────────────────────────────────────────
log_info "Setting file ownership (www-data)..."
chown -R www-data:www-data "$PTERO_PANEL" \
    || log_warn "chown reported an error — you may need to set ownership manually."

log_info "Restarting queue workers..."
php artisan queue:restart || log_warn "queue:restart reported an error."

log_info "Bringing panel back online..."
php artisan up || die "php artisan up failed."

chown -R www-data:www-data "$PTERO_PANEL" 2>/dev/null || true

cd "$ORIG_DIR" || true

log_info "To update Composer dependencies, run (as a non-root user):"
log_info "  composer install --no-dev --optimize-autoloader"
echo
log_success "Blueprint removal complete."
print_outro
