#!/usr/bin/env bash
# setup.sh - Workstation bootstrap entrypoint using declarative mise bootstrap

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ANSI color codes & loggers
COLOR_BLUE='\033[0;34m'
COLOR_GREEN='\033[0;32m'
COLOR_YELLOW='\033[0;33m'
COLOR_BOLD='\033[1m'
COLOR_RESET='\033[0m'

log_info() { printf "${COLOR_BLUE}${COLOR_BOLD}[INFO]${COLOR_RESET} %s\n" "$*"; }
log_success() { printf "${COLOR_GREEN}${COLOR_BOLD}[OK]${COLOR_RESET} %s\n" "$*"; }
log_warn() { printf "${COLOR_YELLOW}${COLOR_BOLD}[WARN]${COLOR_RESET} %s\n" "$*"; }
log_error() { printf "\033[0;31m\033[1m[ERROR]\033[0m %s\n" "$*" >&2; }

SUDO_KEEPALIVE_PID=""
cleanup() {
    if [ -n "${SUDO_KEEPALIVE_PID}" ] && kill -0 "${SUDO_KEEPALIVE_PID}" 2>/dev/null; then
        kill "${SUDO_KEEPALIVE_PID}" 2>/dev/null || true
    fi
}
trap cleanup EXIT INT TERM

# Export corporate / custom CA bundle if present (needed before .zshrc is active)
configure_ca_bundle() {
    local ca_bundle="${HOME}/cacerts/cabundle.pem"
    if [ -f "${ca_bundle}" ]; then
        export SSL_CERT_FILE="${ca_bundle}"
        export NODE_EXTRA_CA_CERTS="${ca_bundle}"
        export CURL_CA_BUNDLE="${ca_bundle}"
        export GIT_SSL_CAINFO="${ca_bundle}"
        export REQUESTS_CA_BUNDLE="${ca_bundle}"
        export PIP_CERT="${ca_bundle}"
        export UV_CA_BUNDLE="${ca_bundle}"
        export HTTPLIB2_CA_CERTS="${ca_bundle}"
        log_info "Loaded custom CA certificate bundle from ${ca_bundle}"
    fi
}

run_priv() {
    if [ "$EUID" -eq 0 ]; then
        "$@"
    elif command -v sudo >/dev/null 2>&1; then
        sudo "$@"
    else
        log_error "Root privileges are required for '$*', and 'sudo' is not installed."
        exit 1
    fi
}

init_sudo() {
    if [ "$EUID" -ne 0 ] && command -v sudo >/dev/null 2>&1; then
        sudo -v || { log_error "Failed to authenticate with sudo."; exit 1; }
        if [ -z "${SUDO_KEEPALIVE_PID}" ]; then
            (while true; do sudo -n true; sleep 50; kill -0 "$$" 2>/dev/null || exit 0; done) &
            SUDO_KEEPALIVE_PID=$!
        fi
    fi
}

ensure_curl_installed() {
    if command -v curl >/dev/null 2>&1; then
        return 0
    fi
    log_warn "curl not found. Installing curl and ca-certificates via apt-get..."
    if ! command -v apt-get >/dev/null 2>&1; then
        log_error "curl is not installed and apt-get is unavailable."
        return 1
    fi
    init_sudo
    run_priv env DEBIAN_FRONTEND=noninteractive apt-get update -y
    run_priv env DEBIAN_FRONTEND=noninteractive apt-get install -y curl ca-certificates
}

ensure_mise_installed() {
    export PATH="${HOME}/.local/bin:${PATH}"
    if command -v mise >/dev/null 2>&1; then
        log_info "mise CLI already installed: $(mise --version | head -n 1)"
    else
        ensure_curl_installed
        log_info "mise CLI not found. Installing mise via https://mise.run..."
        curl -fsSL --retry 3 https://mise.run | sh
        export PATH="${HOME}/.local/bin:${PATH}"
        if ! command -v mise >/dev/null 2>&1; then
            log_error "Failed to locate mise after installation."
            return 1
        fi
        log_success "mise installed successfully: $(mise --version | head -n 1)"
    fi

    # Trust repository mise configuration files non-interactively
    mise trust --quiet "${SCRIPT_DIR}/mise.toml" >/dev/null 2>&1 || true
    mise trust --quiet "${SCRIPT_DIR}/dotfiles/.config/mise/config.toml" >/dev/null 2>&1 || true

    # On a fresh machine before dotfiles are symlinked, expose repo global config to mise
    if [ ! -e "${HOME}/.config/mise/config.toml" ]; then
        export MISE_CONFIG_DIR="${SCRIPT_DIR}/dotfiles/.config/mise"
    fi
}

# Prevent running master setup script directly as root (unless explicitly allowed in containers/CI)
ALLOW_ROOT="${ALLOW_ROOT:-0}"
for arg in "$@"; do
    if [ "$arg" = "--allow-root" ]; then
        ALLOW_ROOT=1
        break
    fi
done

if [ "$EUID" -eq 0 ] && [ "${ALLOW_ROOT}" != "1" ]; then
    log_error "Do not run setup.sh as root or with sudo."
    log_error "Run as your normal user: ./setup.sh (sudo credentials will be requested when needed)"
    log_error "If running in a Docker container or CI environment as root, pass --allow-root or set ALLOW_ROOT=1."
    exit 1
fi

show_help() {
    cat <<EOF
Usage: ./setup.sh [OPTIONS] [-- EXTRA_MISE_ARGS...]

Master bootstrap script for personal development environment on Ubuntu 24.04+.
Executes declarative whole-machine provisioning via 'mise bootstrap' (with rootless Docker).

Modes:
  --all, --bootstrap Run complete setup via 'mise bootstrap' (default)
  --plan             Show planned resource changes without applying ('mise bootstrap plan')
  --status           Show current convergence status ('mise bootstrap status')
  --dry-run          Simulate execution without applying changes ('mise bootstrap --dry-run')

Partial / Task Targets (combinable for --packages, --dotfiles, --tools):
  --packages         Install system APT packages & Docker setup ('mise bootstrap --only packages')
  --dotfiles         Symlink dotfiles and merge agent settings ('mise bootstrap --only dotfiles')
  --tools            Install developer runtimes and CLI tools ('mise bootstrap --only tools')
  --fonts            Install MesloLGS NF fonts ('mise run fonts')
  --obsidian         Install Obsidian via Flatpak ('mise run obsidian')
  --tmux             Install Tmux plugins headlessly via TPM ('mise run tmux-plugins')
  --nvim             Bootstrap Neovim plugins headlessly ('mise run nvim-plugins')

Flags:
  --allow-root       Allow running setup as root (e.g. inside containers or CI)
  -h, --help         Show this help message and exit

Standalone Utilities:
  ./scripts/cleanup-legacy.sh  Clean up legacy system packages (supports --dry-run, --all, --uninstall-mise, --uninstall-docker)

Examples:
  ./setup.sh                      # Full end-to-end bootstrap
  ./setup.sh --plan               # Inspect what changes will be applied
  ./setup.sh --status             # Check convergence status of all parts
  ./setup.sh --dry-run            # Simulate run without applying changes
  ./setup.sh --packages --tools   # Apply only system packages and developer tools
  ./setup.sh --fonts              # Install terminal fonts only
EOF
}

MODE=""
ONLY_PARTS=()
TASKS=()
EXTRA_ARGS=()

set_exclusive_mode() {
    local requested="$1"
    if [ -n "${MODE}" ] && [ "${MODE}" != "${requested}" ]; then
        log_error "Conflicting mode flags: '--${MODE}' and '--${requested}' cannot be combined."
        exit 1
    fi
    MODE="${requested}"
}

add_only_part() {
    local part="$1"
    local existing
    if [ "${#ONLY_PARTS[@]}" -gt 0 ]; then
        for existing in "${ONLY_PARTS[@]}"; do
            [ "${existing}" = "${part}" ] && return 0
        done
    fi
    ONLY_PARTS+=("${part}")
}

add_task() {
    local task="$1"
    local existing
    if [ "${#TASKS[@]}" -gt 0 ]; then
        for existing in "${TASKS[@]}"; do
            [ "${existing}" = "${task}" ] && return 0
        done
    fi
    TASKS+=("${task}")
}

while [ $# -gt 0 ]; do
    case "$1" in
        --all|--bootstrap)
            set_exclusive_mode "bootstrap"
            shift
            ;;
        --plan)
            set_exclusive_mode "plan"
            shift
            ;;
        --status)
            set_exclusive_mode "status"
            shift
            ;;
        --dry-run)
            set_exclusive_mode "dry-run"
            shift
            ;;
        --packages)
            add_only_part "packages"
            add_only_part "services"
            shift
            ;;
        --dotfiles)
            add_only_part "dotfiles"
            shift
            ;;
        --tools)
            add_only_part "tools"
            shift
            ;;
        --fonts)
            add_task "fonts"
            shift
            ;;
        --obsidian)
            add_task "obsidian"
            shift
            ;;
        --tmux)
            add_task "tmux-plugins"
            shift
            ;;
        --nvim)
            add_task "nvim-plugins"
            shift
            ;;
        --allow-root)
            ALLOW_ROOT=1
            shift
            ;;
        -h|--help)
            show_help
            exit 0
            ;;
        --)
            shift
            EXTRA_ARGS+=("$@")
            break
            ;;
        *)
            EXTRA_ARGS+=("$1")
            shift
            ;;
    esac
done

if [ -n "${MODE}" ] && { [ "${#ONLY_PARTS[@]}" -gt 0 ] || [ "${#TASKS[@]}" -gt 0 ]; }; then
    log_error "Cannot combine '--${MODE}' with partial/task flags (${ONLY_PARTS[*]:-} ${TASKS[*]:-})."
    exit 1
fi

if [ -z "${MODE}" ]; then
    if [ "${#ONLY_PARTS[@]}" -gt 0 ] || [ "${#TASKS[@]}" -gt 0 ]; then
        MODE="partial"
    else
        MODE="bootstrap"
    fi
fi

printf "${COLOR_BLUE}${COLOR_BOLD}"
cat << "EOF"
============================================================
           🚀 Personal Dev Setup Bootstrap 🚀
============================================================
EOF
printf "${COLOR_RESET}\n"

START_TIME=$(date +%s)

configure_ca_bundle
ensure_mise_installed

READ_ONLY_MODE=0

case "$MODE" in
    plan)
        READ_ONLY_MODE=1
        log_info "Previewing planned bootstrap changes..."
        mise -C "${SCRIPT_DIR}" bootstrap plan "${EXTRA_ARGS[@]}"
        ;;
    status)
        READ_ONLY_MODE=1
        log_info "Checking current bootstrap convergence status..."
        mise -C "${SCRIPT_DIR}" bootstrap status "${EXTRA_ARGS[@]}"
        ;;
    dry-run)
        READ_ONLY_MODE=1
        log_info "Simulating workstation setup (dry-run)..."
        mise -C "${SCRIPT_DIR}" bootstrap --dry-run "${EXTRA_ARGS[@]}"
        ;;
    partial)
        if [ "${#ONLY_PARTS[@]}" -gt 0 ]; then
            for p in "${ONLY_PARTS[@]}"; do
                if [ "$p" = "packages" ] || [ "$p" = "services" ]; then
                    init_sudo
                    break
                fi
            done
            JOINED_PARTS="$(IFS=,; echo "${ONLY_PARTS[*]}")"
            BOOTSTRAP_FLAGS=(--only "${JOINED_PARTS}" --yes)
            for p in "${ONLY_PARTS[@]}"; do
                if [ "$p" = "dotfiles" ]; then
                    BOOTSTRAP_FLAGS+=(--force-dotfiles)
                    break
                fi
            done
            log_info "Applying selected bootstrap parts: ${JOINED_PARTS}..."
            mise -C "${SCRIPT_DIR}" bootstrap "${BOOTSTRAP_FLAGS[@]}" "${EXTRA_ARGS[@]}"
        fi
        if [ "${#TASKS[@]}" -gt 0 ]; then
            for t in "${TASKS[@]}"; do
                log_info "Running task '${t}'..."
                mise -C "${SCRIPT_DIR}" run "${t}" "${EXTRA_ARGS[@]}"
            done
        fi
        ;;
    bootstrap)
        init_sudo
        log_info "Running full declarative workstation setup via mise bootstrap..."
        mise -C "${SCRIPT_DIR}" bootstrap --yes --force-dotfiles "${EXTRA_ARGS[@]}"
        ;;
esac

END_TIME=$(date +%s)
DURATION=$((END_TIME - START_TIME))

echo ""
if [ "${READ_ONLY_MODE}" -eq 1 ]; then
    log_success "Inspection completed in ${DURATION}s (no changes applied)."
else
    printf "${COLOR_GREEN}${COLOR_BOLD}"
    cat << "EOF"
============================================================
           ✨ Development Setup Complete! ✨
============================================================
EOF
    printf "${COLOR_RESET}\n"
    log_success "Completed in ${DURATION}s."
    log_info "Next Steps:"
    echo "  1. Switch to Zsh or restart your terminal: exec zsh"
    echo "  2. Verify rootless Docker daemon: docker context show && docker info"
    echo "  3. Configure your terminal font to MesloLGS NF"
    echo "  4. Launch Neovim ('nvim') and Obsidian ('obsidian')"
    echo ""
fi
