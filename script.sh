#!/bin/bash
# =============================================================================
# Redprint - Main Entry Point
# =============================================================================
set -uo pipefail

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

# ── Error trap ────────────────────────────────────────────────────────────────
trap 'log_error "Unexpected error on line ${LINENO}. Exiting."; exit 1' ERR

# ── Root check ────────────────────────────────────────────────────────────────
(( $(id -u) == 0 )) || die "This script must be run as root."

# ── OS detection ─────────────────────────────────────────────────────────────
detect_os() {
    if [[ -f /etc/redhat-release ]]; then
        OT="rhel"
        log_info "Detected OS: RHEL / Rocky / AlmaLinux"
    elif [[ -f /etc/debian_version ]]; then
        OT="deb"
        log_info "Detected OS: Debian / Ubuntu"
    else
        die "Unsupported OS. Check https://github.com/Red-print/Redprint for supported systems."
    fi
}

# ── RAM check ─────────────────────────────────────────────────────────────────
check_ram() {
    local tm
    tm=$(free -tk 2>/dev/null | awk 'NR==2 {print $2}') || { log_warn "Could not read memory info."; return; }
    if (( tm < 2097152 )); then
        log_warn "Less than 2 GB of RAM detected (${tm} kB). Performance may be degraded."
        log_warn "Consider adding more RAM before proceeding."
    fi
}

# ── Remote script runner ──────────────────────────────────────────────────────
run_remote() {
    local url="$1"
    local tmp
    tmp=$(mktemp /tmp/redprint_XXXXXX.sh) || die "Failed to create temp file."
    trap 'rm -f "$tmp"' RETURN

    log_info "Fetching: $url"
    if ! curl -fsSL "$url" -o "$tmp" 2>/dev/null; then
        die "Failed to download script from: $url"
    fi
    [[ -s "$tmp" ]] || die "Downloaded script is empty: $url"

    bash "$tmp"
}

# ── Banner ────────────────────────────────────────────────────────────────────
print_banner() {
    echo -e "${P}"
    cat << "EOF"
  ____          _            _       _
 |  _ \ ___  __| |_ __  _ __(_)_ __ | |_
 | |_) / _ \/ _` | '_ \| '__| | '_ \| __|
 |  _ <  __/ (_| | |_) | |  | | | | | |_
 |_| \_\___|\__,_| .__/|_|  |_|_| |_|\__|
                 |_|
EOF
    echo -e "${NC}"
}

# ── Main ──────────────────────────────────────────────────────────────────────
main() {
    local dlr='https://raw.githubusercontent.com/Red-print/Redprint/main/'

    detect_os
    check_ram
    print_banner

    echo -e "${Y}This script is sponsored by ${R}elixior.cloud${NC}"
    echo
    echo -e "${G}Select an option:${NC}"
    echo -e "  ${Y}1)${NC} Install Blueprint"
    echo -e "  ${Y}2)${NC} Uninstall Blueprint"
    echo -e "  ${Y}3)${NC} Update Pterodactyl & Blueprint"
    echo -e "  ${Y}4)${NC} Delete Pterodactyl & Blueprint"
    echo -e "  ${Y}q)${NC} Quit"
    echo

    while true; do
        read -rp "$(echo -e "${Y}Enter your choice (1-4, q): ${NC}")" choice
        case "$choice" in
            1) run_remote "${dlr}${OT}-dl.sh";   break ;;
            2) run_remote "${dlr}${OT}-rmb.sh";  break ;;
            3) run_remote "${dlr}${OT}-up.sh";   break ;;
            4) run_remote "${dlr}${OT}-rmpb.sh"; break ;;
            q|Q) log_info "Exiting."; exit 0 ;;
            *) log_warn "Invalid choice '${choice}'. Please enter 1, 2, 3, 4, or q." ;;
        esac
    done
}

main "$@"
