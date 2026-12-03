#!/usr/bin/env bash
# setup.sh - Minimal zero-dependency Day-0 bootstrapper (works before 'make' or 'mise' exist)
# For Day-2 tasks and modular targets, use 'make help'.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log_info()    { printf "\033[1;34m[INFO]\033[0m %s\n" "$*"; }
log_success() { printf "\033[1;32m[OK]\033[0m %s\n" "$*"; }
log_error()   { printf "\033[1;31m[ERROR]\033[0m %s\n" "$*" >&2; }

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    cat <<EOF
Usage: ./setup.sh [--allow-root] [MISE_BOOTSTRAP_FLAGS...]

Minimal Day-0 workstation bootstrapper for Ubuntu 24.04+.
Installs curl/make/mise if missing, configures CA certs & sudo keepalive,
and runs 'mise bootstrap --yes --force-dotfiles'.

Once bootstrapped, use 'make' for Day-2 targets ('make help', 'make status', 'make plan', 'make clean').

Examples:
  ./setup.sh              # Full Day-0 bootstrap
  ./setup.sh --dry-run    # Simulate full bootstrap without applying changes
EOF
    exit 0
fi

ALLOW_ROOT="${ALLOW_ROOT:-0}"
MISE_ARGS=()
for arg in "$@"; do
    if [[ "${arg}" == "--allow-root" ]]; then
        ALLOW_ROOT=1
    else
        MISE_ARGS+=("${arg}")
    fi
done

if [[ "${EUID}" -eq 0 && "${ALLOW_ROOT}" != "1" ]]; then
    log_error "Do not run setup.sh as root or with sudo. Run './setup.sh' as your normal user."
    log_error "(Pass --allow-root or ALLOW_ROOT=1 inside containers/CI.)"
    exit 1
fi

# Auto-load corporate CA bundle if present (before .zshrc is active)
CA_BUNDLE="${HOME}/cacerts/cabundle.pem"
if [[ -f "${CA_BUNDLE}" ]]; then
    export SSL_CERT_FILE="${CA_BUNDLE}" NODE_EXTRA_CA_CERTS="${CA_BUNDLE}" \
           CURL_CA_BUNDLE="${CA_BUNDLE}" GIT_SSL_CAINFO="${CA_BUNDLE}" \
           REQUESTS_CA_BUNDLE="${CA_BUNDLE}" PIP_CERT="${CA_BUNDLE}" \
           UV_CA_BUNDLE="${CA_BUNDLE}" HTTPLIB2_CA_CERTS="${CA_BUNDLE}"
fi

# Authenticate sudo & maintain keepalive only when not running --dry-run
DRY_RUN=0
for arg in "${MISE_ARGS[@]}"; do
    [[ "${arg}" == "-n" || "${arg}" == "--dry-run" ]] && DRY_RUN=1
done

KEEPALIVE_PID=""
cleanup() { [[ -n "${KEEPALIVE_PID}" ]] && kill "${KEEPALIVE_PID}" 2>/dev/null || true; }
trap cleanup EXIT INT TERM

if [[ "${DRY_RUN}" -eq 0 && "${EUID}" -ne 0 ]] && command -v sudo >/dev/null 2>&1; then
    sudo -v || { log_error "Failed to authenticate with sudo."; exit 1; }
    (while true; do sudo -n true; sleep 50; kill -0 "$$" 2>/dev/null || exit 0; done) &
    KEEPALIVE_PID=$!
fi

# Ensure curl, ca-certificates, and make exist on minimal Ubuntu images
if ! command -v curl >/dev/null 2>&1 || ! command -v make >/dev/null 2>&1; then
    log_info "Installing prerequisite APT packages (curl, ca-certificates, make)..."
    if [[ "${EUID}" -eq 0 ]]; then
        DEBIAN_FRONTEND=noninteractive apt-get update -y && DEBIAN_FRONTEND=noninteractive apt-get install -y curl ca-certificates make
    else
        sudo DEBIAN_FRONTEND=noninteractive apt-get update -y && sudo DEBIAN_FRONTEND=noninteractive apt-get install -y curl ca-certificates make
    fi
fi

# Ensure mise CLI is installed and repository configs are trusted
export PATH="${HOME}/.local/bin:${PATH}"
if ! command -v mise >/dev/null 2>&1; then
    log_info "Installing mise via https://mise.run..."
    curl -fsSL --retry 3 https://mise.run | sh
fi
mise trust --quiet "${SCRIPT_DIR}/mise.toml" >/dev/null 2>&1 || true
mise trust --quiet "${SCRIPT_DIR}/dotfiles/.config/mise/config.toml" >/dev/null 2>&1 || true
[[ ! -e "${HOME}/.config/mise/config.toml" ]] && export MISE_CONFIG_DIR="${SCRIPT_DIR}/dotfiles/.config/mise"
export MISE_CONFIG_ROOT="${SCRIPT_DIR}"

log_info "Running declarative workstation bootstrap via mise..."
mise -C "${SCRIPT_DIR}" bootstrap --yes --force-dotfiles "${MISE_ARGS[@]}"

if [[ "${DRY_RUN}" -eq 0 ]]; then
    printf "\n"
    log_success "Workstation setup complete! Next steps:"
    echo "  1. Switch to Zsh:          exec zsh"
    echo "  2. Verify rootless Docker: docker context show && docker info"
    echo "  3. Set terminal font:      MesloLGS NF"
    echo "  4. Day-2 commands:         make help"
fi
