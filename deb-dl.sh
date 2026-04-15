#!/bin/bash
# =============================================================================
# Redprint - Install Blueprint  (Debian / Ubuntu)
# =============================================================================
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib-common.sh
source "${SCRIPT_DIR}/lib-common.sh" 2>/dev/null || true

trap 'stop_spinner; log_error "Script failed on line ${LINENO}."; exit 1' ERR

# ── Root check ────────────────────────────────────────────────────────────────
(( $(id -u) == 0 )) || die "This script must be run as root."

# ── Pre-flight dependency check ───────────────────────────────────────────────
require_cmd curl wget unzip apt-get

# ── Get panel path ────────────────────────────────────────────────────────────
prompt_panel_dir

# ── Install system dependencies ───────────────────────────────────────────────
log_info "Installing system dependencies..."
start_spinner "Installing dependencies"

apt-get install -y ca-certificates curl gnupg unzip zip &>/dev/null \
    || { stop_spinner; die "Failed to install base packages via apt-get."; }

mkdir -p /etc/apt/keyrings

curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key \
    | gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg --yes &>/dev/null \
    || { stop_spinner; die "Failed to import NodeSource GPG key."; }

echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_20.x nodistro main" \
    | tee /etc/apt/sources.list.d/nodesource.list &>/dev/null \
    || { stop_spinner; die "Failed to write NodeSource apt source."; }

apt-get update &>/dev/null \
    || { stop_spinner; die "apt-get update failed."; }

apt-get install -y nodejs npm &>/dev/null \
    || { stop_spinner; die "Failed to install Node.js / npm."; }

npm install -g yarn &>/dev/null \
    || { stop_spinner; die "Failed to install Yarn globally."; }

stop_spinner
log_success "System dependencies installed."

# ── Yarn install ──────────────────────────────────────────────────────────────
cd "$PTERO_PANEL" || die "Cannot change to panel directory: ${PTERO_PANEL}"

log_info "Running yarn install..."
yarn install --silent || die "yarn install failed."
log_success "Yarn packages installed."

# ── Modified-panel check ──────────────────────────────────────────────────────
log_info "Checking if panel files have been modified..."
IS_MODIFIED=false

check_file() {
    local remote_url="$1"
    local local_file="$2"
    if [[ ! -f "$local_file" ]]; then
        log_warn "Local file not found for comparison: ${local_file}"
        return
    fi
    local remote_hash local_hash
    remote_hash=$(curl -fsSL "$remote_url" 2>/dev/null | md5sum | cut -d' ' -f1) \
        || { log_warn "Could not fetch remote file for comparison: ${remote_url}"; return; }
    local_hash=$(md5sum "$local_file" | cut -d' ' -f1)
    [[ "$remote_hash" == "$local_hash" ]] && IS_MODIFIED=true
}

check_file \
    "https://raw.githubusercontent.com/pterodactyl/panel/develop/routes/admin.php" \
    "${PTERO_PANEL}routes/admin.php"

check_file \
    "https://raw.githubusercontent.com/pterodactyl/panel/develop/resources/scripts/routers/routes.ts" \
    "${PTERO_PANEL}resources/scripts/routers/routes.ts"

if [[ "$IS_MODIFIED" == "true" ]]; then
    die "Blueprint detected the panel files have been modified. Aborting."
fi
log_success "Panel file check passed."

# ── Fetch latest Blueprint release URL ───────────────────────────────────────
log_info "Fetching latest Blueprint release..."
DOWNLOAD_URL=$(curl -fsSL https://api.github.com/repos/BlueprintFramework/framework/releases/latest \
    | grep 'browser_download_url' | cut -d '"' -f 4) \
    || die "Failed to query GitHub API for Blueprint releases."

[[ -n "$DOWNLOAD_URL" ]] || die "Could not parse a download URL from the GitHub API response."
log_success "Download URL: ${DOWNLOAD_URL}"

# ── Download and extract Blueprint ───────────────────────────────────────────
log_info "Downloading Blueprint..."
wget -q "$DOWNLOAD_URL" -O latest_release.zip \
    || die "Failed to download Blueprint from: ${DOWNLOAD_URL}"

log_info "Extracting Blueprint..."
unzip -o latest_release.zip &>/dev/null \
    || die "Failed to extract latest_release.zip."

rm -f latest_release.zip

# ── Run Blueprint installer ───────────────────────────────────────────────────
[[ -f "blueprint.sh" ]] || die "blueprint.sh not found after extraction."
chmod +x blueprint.sh

log_info "Running Blueprint installer..."
./blueprint.sh || die "Blueprint installer exited with an error."

log_success "Blueprint installation complete."
print_outro
