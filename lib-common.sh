#!/bin/bash
# =============================================================================
# Redprint - Shared Library  (sourced by all sub-scripts)
# =============================================================================

# ── Colors ────────────────────────────────────────────────────────────────────
R='\033[0;31m'
G='\033[0;32m'
P="\033[38;2;217;18;251m"
Y='\033[1;33m'
B='\033[0;34m'
NC='\033[0m'

# ── Logging ───────────────────────────────────────────────────────────────────
log_info()    { echo -e "${B}[INFO]${NC}  $*"; }
log_success() { echo -e "${G}[OK]${NC}    $*"; }
log_warn()    { echo -e "${Y}[WARN]${NC}  $*"; }
log_error()   { echo -e "${R}[ERROR]${NC} $*" >&2; }
die()         { log_error "$*"; exit 1; }

# ── Spinner ───────────────────────────────────────────────────────────────────
SPINNER_PID=""

start_spinner() {
    local msg="${1:-Working...}"
    printf "%s " "$msg"
    (
        while true; do
            for s in '/' '-' '\\' '|'; do
                printf "\r%s %s" "$msg" "$s"
                sleep 0.15
            done
        done
    ) &
    SPINNER_PID=$!
    disown "$SPINNER_PID" 2>/dev/null || true
}

stop_spinner() {
    if [[ -n "$SPINNER_PID" ]]; then
        kill "$SPINNER_PID" 2>/dev/null || true
        wait "$SPINNER_PID" 2>/dev/null || true
        SPINNER_PID=""
    fi
    printf "\r\033[K"
}

# ── Cleanup trap helper ───────────────────────────────────────────────────────
cleanup() {
    stop_spinner
}
trap cleanup EXIT

# ── Path formatting ───────────────────────────────────────────────────────────
ensure_path_format() {
    local path="$1"
    [[ "$path" != /* ]] && path="/$path"
    [[ "$path" != */ ]] && path="$path/"
    echo "$path"
}

# ── Panel directory prompt + validation ───────────────────────────────────────
prompt_panel_dir() {
    local default="/var/www/pterodactyl/"
    echo
    read -rp "$(echo -e "${Y}Path to panel directory [${default}]: ${NC}")" PTERO_PANEL
    PTERO_PANEL="${PTERO_PANEL:-$default}"
    PTERO_PANEL="$(ensure_path_format "$PTERO_PANEL")"

    [[ -d "$PTERO_PANEL" ]] || die "Panel directory '${PTERO_PANEL}' does not exist."
    log_success "Panel directory: ${PTERO_PANEL}"
    export PTERO_PANEL
}

# ── Confirm prompt ────────────────────────────────────────────────────────────
confirm() {
    # Usage: confirm "Are you sure?" || exit 0
    local prompt="${1:-Continue?}"
    while true; do
        read -rp "$(echo -e "${Y}${prompt} (${G}y${Y}/${R}n${NC}): ")" ans
        case "$ans" in
            y|Y) return 0 ;;
            n|N) return 1 ;;
            *) log_warn "Please answer y or n." ;;
        esac
    done
}

# ── Command existence check ───────────────────────────────────────────────────
require_cmd() {
    for cmd in "$@"; do
        command -v "$cmd" &>/dev/null || die "Required command not found: ${cmd}"
    done
}

# ── Run a command with error context ─────────────────────────────────────────
run_or_die() {
    local desc="$1"; shift
    log_info "$desc"
    "$@" || die "Failed: $desc"
}

# ── Outro banner ─────────────────────────────────────────────────────────────
print_outro() {
    echo
    echo -e "${P}Thanks for using Redprint!"
    echo -e "If you found it helpful, please consider sharing and/or starring our GitHub repo.${NC}"
    echo
    echo -e "${P}"
    cat << "EOF"
  ,ad8PPPP88b,     ,d88PPPP8ba,
 d8P"      "Y8b, ,d8P"      "Y8b
dP'           "8a8"           `Yd
8(              "              )8
I8                             8I
 Yb,                         ,dP
  "8a,                     ,a8"
    "8a,                 ,a8"
      "Yba             adP"
        `Y8a         a8P'
          `88,     ,88'
            "8b   d8"
             "8b d8"
              `888'
                "
EOF
    echo -e "${NC}"
}
