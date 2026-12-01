#!/usr/bin/env bash
# cleanup-legacy.sh - Safely clean up system packages, version managers, and binaries superseded by mise

set -euo pipefail

# Helper functions
log_info() { printf "\033[0;34m\033[1m[INFO]\033[0m %s\n" "$*"; }
log_success() { printf "\033[0;32m\033[1m[OK]\033[0m %s\n" "$*"; }
log_warn() { printf "\033[0;33m\033[1m[WARN]\033[0m %s\n" "$*"; }
log_error() { printf "\033[0;31m\033[1m[ERROR]\033[0m %s\n" "$*" >&2; }
has_cmd() { command -v "$1" >/dev/null 2>&1; }

is_apt_installed() {
    dpkg-query -W -f='${db:Status-Status}\n' "$1" 2>/dev/null | grep -qx 'installed'
}

has_element() {
    local needle="$1"
    shift
    local item
    for item in "$@"; do
        [ "${item}" = "${needle}" ] && return 0
    done
    return 1
}

can_run_priv() {
    if [ "$EUID" -eq 0 ]; then
        return 0
    fi
    if ! has_cmd sudo; then
        return 1
    fi
    if sudo -n true 2>/dev/null; then
        return 0
    fi
    if [ -t 0 ]; then
        sudo -v
        return $?
    fi
    return 1
}

run_priv() {
    if [ "$EUID" -eq 0 ]; then
        "$@"
    elif can_run_priv; then
        sudo "$@"
    else
        log_error "Root privileges required for '$*', and no interactive sudo session is available."
        return 1
    fi
}

TARGET_USER="${SUDO_USER:-${USER:-$(id -un 2>/dev/null || whoami)}}"
TARGET_HOME="$(getent passwd "${TARGET_USER}" 2>/dev/null | cut -d: -f6 || true)"
if [ -z "${TARGET_HOME}" ]; then
    TARGET_HOME="${HOME:-}"
fi
if [ -z "${TARGET_HOME}" ] || [ "${TARGET_HOME}" = "/" ]; then
    log_error "Refusing to run with unsafe TARGET_HOME='${TARGET_HOME}'."
    exit 1
fi

DRY_RUN=false
ASSUME_YES=false
UNINSTALL_MISE=false
UNINSTALL_DOCKER=false
PRUNE_DOCKER=false

show_help() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Safely clean up legacy system packages, version managers (asdf/pipx), and binaries superseded by mise.
By default, preserves your active mise and Docker installations.

Options:
  --dry-run           Simulate cleanup without making any changes
  --prune-docker      Prune stopped Docker containers, dangling build cache, and unused networks
  --uninstall-mise    Completely remove mise, its runtimes, shims, caches, and config
  --uninstall-docker  Completely remove Docker CE, rootless/system services, containers, and data
  --all               Full teardown: legacy packages + --uninstall-mise + --uninstall-docker
  -y, --yes           Skip interactive confirmation prompts for destructive teardown flags
  -h, --help          Show this help message and exit

Examples:
  ./scripts/cleanup-legacy.sh --dry-run
  ./scripts/cleanup-legacy.sh
  ./scripts/cleanup-legacy.sh --uninstall-mise --dry-run
  ./scripts/cleanup-legacy.sh --uninstall-docker --dry-run
  ./scripts/cleanup-legacy.sh --all --dry-run
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --all)
            UNINSTALL_MISE=true
            UNINSTALL_DOCKER=true
            shift
            ;;
        --dry-run)
            DRY_RUN=true
            shift
            ;;
        --prune-docker)
            PRUNE_DOCKER=true
            shift
            ;;
        --uninstall-mise)
            UNINSTALL_MISE=true
            shift
            ;;
        --uninstall-docker)
            UNINSTALL_DOCKER=true
            shift
            ;;
        -y|--yes)
            ASSUME_YES=true
            shift
            ;;
        -h|--help)
            show_help
            exit 0
            ;;
        *)
            log_error "Unknown option: $1"
            show_help
            exit 1
            ;;
    esac
done

# Require explicit confirmation for destructive teardown operations
if [ "${DRY_RUN}" = false ] && [ "${ASSUME_YES}" = false ]; then
    DESTRUCTIVE_TARGETS=()
    [ "${UNINSTALL_MISE}" = true ] && DESTRUCTIVE_TARGETS+=("mise (all runtimes, shims, and ~/.config/mise)")
    [ "${UNINSTALL_DOCKER}" = true ] && DESTRUCTIVE_TARGETS+=("Docker (all containers, images, volumes, and services)")

    if [ "${#DESTRUCTIVE_TARGETS[@]}" -gt 0 ]; then
        log_warn "Destructive teardown requested for:"
        for target in "${DESTRUCTIVE_TARGETS[@]}"; do
            log_warn "  - ${target}"
        done
        if [ ! -t 0 ]; then
            log_error "Non-interactive shell detected. Re-run with --yes to confirm or --dry-run to preview."
            exit 1
        fi
        printf "Are you sure you want to permanently delete these components? [y/N] "
        read -r reply
        case "${reply}" in
            [yY]|[yY][eE][sS]) ;;
            *)
                log_info "Aborted by user."
                exit 0
                ;;
        esac
    fi
fi

log_info "Evaluating legacy system packages and binaries superseded by mise (user: ${TARGET_USER}, home: ${TARGET_HOME})..."

# 1. User-local binaries (~/.local/bin) superseded by mise
LOCAL_BIN="${TARGET_HOME}/.local/bin"
LOCAL_REMOVALS=(
    "${LOCAL_BIN}/terraform"
    "${LOCAL_BIN}/fd"
    "${LOCAL_BIN}/ruff"
    "${LOCAL_BIN}/openstack"
    "${LOCAL_BIN}/pre-commit"
    "${LOCAL_BIN}/powerline"
    "${LOCAL_BIN}/powerline-config"
    "${LOCAL_BIN}/powerline-daemon"
    "${LOCAL_BIN}/powerline-lint"
    "${LOCAL_BIN}/powerline-render"
    "${LOCAL_BIN}/chardetect"
    "${LOCAL_BIN}/gcloud"
    "${LOCAL_BIN}/gsutil"
    "${LOCAL_BIN}/bq"
)

for file in "${LOCAL_REMOVALS[@]}"; do
    if [ -e "${file}" ] || [ -L "${file}" ]; then
        if [ "${DRY_RUN}" = true ]; then
            log_info "[DRY-RUN] Would remove user binary: ${file}"
        else
            rm -f "${file}"
            log_success "Removed user binary: ${file}"
        fi
    fi
done

# 2. Legacy asdf installation & ~/.tool-versions (superseded by mise config.toml)
ASDF_REMOVALS=(
    "${TARGET_HOME}/.asdf"
    "${TARGET_HOME}/.tool-versions"
)
for asdf_path in "${ASDF_REMOVALS[@]}"; do
    if [ -e "${asdf_path}" ] || [ -L "${asdf_path}" ]; then
        if [ "${DRY_RUN}" = true ]; then
            log_info "[DRY-RUN] Would remove legacy asdf file/dir: ${asdf_path}"
        else
            [ -d "${asdf_path}" ] && chmod -R u+w "${asdf_path}" 2>/dev/null || true
            rm -rf "${asdf_path}"
            log_success "Removed legacy asdf file/dir: ${asdf_path}"
        fi
    fi
done

# 3. Obsolete backup files and directories in home (using portable patterns)
shopt -s nullglob
HOME_BACKUPS=(
    "${TARGET_HOME}"/nvim_backup_*
    "${TARGET_HOME}"/.vimrc.[0-9]*
    "${TARGET_HOME}"/.vimrc.old.*
    "${TARGET_HOME}/.profile.bak"
    "${TARGET_HOME}/.dotfiles_backup"
    "${TARGET_HOME}"/.zcompdump-*-5.8*
)
shopt -u nullglob

for file in "${HOME_BACKUPS[@]}"; do
    if [ -e "${file}" ] || [ -L "${file}" ]; then
        if [ "${DRY_RUN}" = true ]; then
            log_info "[DRY-RUN] Would remove backup file/dir: ${file}"
        else
            rm -rf "${file}" 2>/dev/null || run_priv rm -rf "${file}"
            log_success "Removed backup file/dir: ${file}"
        fi
    fi
done

# 4. Pipx packages and pipx cleanup (superseded by uv)
if has_cmd pipx; then
    PIPX_PKGS="$(pipx list --short 2>/dev/null || true)"
    if [ -n "${PIPX_PKGS}" ]; then
        if [ "${DRY_RUN}" = true ]; then
            log_info "[DRY-RUN] Would uninstall all pipx packages:"
            while IFS= read -r line; do
                [ -n "${line}" ] && log_info "  - ${line}"
            done <<< "${PIPX_PKGS}"
        else
            log_info "Uninstalling all pipx packages..."
            pipx uninstall-all
            log_success "All pipx packages uninstalled."
        fi
    else
        log_info "No pipx packages found to uninstall."
    fi

    if [ "${DRY_RUN}" = true ]; then
        log_info "[DRY-RUN] Would cleanup pipx (remove APT package and ~/.local/pipx)"
    else
        log_info "Cleaning up pipx..."
        if is_apt_installed pipx; then
            run_priv env DEBIAN_FRONTEND=noninteractive apt-get remove -y pipx
            run_priv env DEBIAN_FRONTEND=noninteractive apt-get autoremove -y
            log_success "Removed pipx APT package."
        fi
        rm -rf "${TARGET_HOME}/.local/pipx" "${TARGET_HOME}/.cache/pipx" "${TARGET_HOME}/.local/state/pipx"
        log_success "Cleaned up pipx directories."
    fi
elif [ -d "${TARGET_HOME}/.local/pipx" ]; then
    if [ "${DRY_RUN}" = true ]; then
        log_info "[DRY-RUN] Would remove leftover pipx directory: ${TARGET_HOME}/.local/pipx"
    else
        rm -rf "${TARGET_HOME}/.local/pipx"
        log_success "Removed leftover pipx directory."
    fi
fi

# 5. APT packages superseded by mise
APT_PACKAGES=(
    neovim
    tmux
    ripgrep
    fd-find
    fzf
    gh
    helm
    vault
    pre-commit
    google-cloud-cli
    google-cloud-sdk
)

INSTALLED_APT=()
for pkg in "${APT_PACKAGES[@]}"; do
    if is_apt_installed "${pkg}"; then
        INSTALLED_APT+=("${pkg}")
    fi
done

# Discover any installed Google Cloud CLI components (e.g. google-cloud-cli-*)
while IFS= read -r pkg; do
    [ -z "${pkg}" ] && continue
    if [ "${#INSTALLED_APT[@]}" -eq 0 ] || ! has_element "${pkg}" "${INSTALLED_APT[@]}"; then
        INSTALLED_APT+=("${pkg}")
    fi
done < <(dpkg-query -W -f='${Package} ${db:Status-Status}\n' 'google-cloud-*' 2>/dev/null | awk '$2 == "installed" {print $1}' || true)

if [ "${#INSTALLED_APT[@]}" -gt 0 ]; then
    if [ "${DRY_RUN}" = true ]; then
        log_info "[DRY-RUN] Would remove APT packages: ${INSTALLED_APT[*]}"
    else
        log_info "Removing superseded APT packages: ${INSTALLED_APT[*]}..."
        run_priv env DEBIAN_FRONTEND=noninteractive apt-get remove -y "${INSTALLED_APT[@]}"
        run_priv env DEBIAN_FRONTEND=noninteractive apt-get autoremove -y
        log_success "APT packages removed."
    fi
else
    log_info "No superseded APT packages found."
fi

# 6. Legacy Docker APT sources and signing keys (superseded by declarative mise-docker.sources)
LEGACY_DOCKER_SOURCES=(
    /etc/apt/sources.list.d/docker.list
    /etc/apt/sources.list.d/docker.list.disabled
    /etc/apt/sources.list.d/docker.list.save
    /etc/apt/keyrings/docker.asc
    /etc/apt/trusted.gpg.d/docker.gpg
)

FOUND_LEGACY_DOCKER=()
for src in "${LEGACY_DOCKER_SOURCES[@]}"; do
    if [ -e "${src}" ] || [ -L "${src}" ]; then
        FOUND_LEGACY_DOCKER+=("${src}")
    fi
done

if [ "${#FOUND_LEGACY_DOCKER[@]}" -gt 0 ]; then
    if [ "${DRY_RUN}" = true ]; then
        log_info "[DRY-RUN] Would remove conflicting legacy Docker APT source(s)/key(s): ${FOUND_LEGACY_DOCKER[*]}"
    else
        log_info "Removing conflicting legacy Docker APT source(s)/key(s): ${FOUND_LEGACY_DOCKER[*]}..."
        run_priv rm -f "${FOUND_LEGACY_DOCKER[@]}"
        log_success "Conflicting legacy Docker APT sources/keys removed."
    fi
else
    log_info "No conflicting legacy Docker APT sources found."
fi

# 6b. Legacy Google Cloud SDK APT sources and signing keys
LEGACY_GCLOUD_SOURCES=(
    /etc/apt/sources.list.d/google-cloud-sdk.list
    /etc/apt/sources.list.d/google-cloud-sdk.list.save
    /etc/apt/sources.list.d/google-cloud-sdk.list.distUpgrade
    /etc/apt/sources.list.d/google-cloud-sdk.sources
    /usr/share/keyrings/cloud.google.gpg
    /usr/share/keyrings/cloud.google.gpg~
    /etc/apt/trusted.gpg.d/cloud.google.gpg
    /etc/apt/keyrings/google-cloud-sdk.gpg
)

FOUND_LEGACY_GCLOUD=()
for src in "${LEGACY_GCLOUD_SOURCES[@]}"; do
    if [ -e "${src}" ] || [ -L "${src}" ]; then
        FOUND_LEGACY_GCLOUD+=("${src}")
    fi
done

if [ "${#FOUND_LEGACY_GCLOUD[@]}" -gt 0 ]; then
    if [ "${DRY_RUN}" = true ]; then
        log_info "[DRY-RUN] Would remove legacy Google Cloud SDK APT source(s)/key(s): ${FOUND_LEGACY_GCLOUD[*]}"
    else
        log_info "Removing legacy Google Cloud SDK APT source(s)/key(s): ${FOUND_LEGACY_GCLOUD[*]}..."
        run_priv rm -f "${FOUND_LEGACY_GCLOUD[@]}"
        log_success "Legacy Google Cloud SDK APT sources/keys removed."
    fi
else
    log_info "No legacy Google Cloud SDK APT sources found."
fi

# 7. Snap packages superseded by mise / obsolete
SNAP_PACKAGES=(
    kubectl
    yq
    cqlsh
    google-cloud-cli
    google-cloud-sdk
)

if has_cmd snap; then
    for snap_pkg in "${SNAP_PACKAGES[@]}"; do
        if snap list "${snap_pkg}" >/dev/null 2>&1; then
            if [ "${DRY_RUN}" = true ]; then
                log_info "[DRY-RUN] Would remove Snap package: ${snap_pkg}"
            else
                log_info "Removing Snap package: ${snap_pkg}..."
                run_priv snap remove "${snap_pkg}"
                log_success "Snap package ${snap_pkg} removed."
            fi
        fi
    done

    # Prune old disabled snap revisions to reclaim disk space
    DISABLED_SNAPS="$(LANG=C snap list --all 2>/dev/null | awk '/disabled/{print $1, $3}' || true)"
    if [ -n "${DISABLED_SNAPS}" ]; then
        if [ "${DRY_RUN}" = true ]; then
            log_info "[DRY-RUN] Would prune disabled snap revisions:"
            while read -r name rev; do
                [ -n "${name}" ] && log_info "  - ${name} (rev ${rev})"
            done <<< "${DISABLED_SNAPS}"
        else
            if can_run_priv; then
                log_info "Pruning disabled snap revisions..."
                while read -r name rev; do
                    if [ -n "${name}" ] && [ -n "${rev}" ]; then
                        run_priv snap remove "${name}" --revision="${rev}" 2>/dev/null || true
                    fi
                done <<< "${DISABLED_SNAPS}"
                log_success "Disabled snap revisions pruned."
            else
                log_warn "Skipping disabled snap revision prune (requires interactive sudo)."
            fi
        fi
    fi
fi

# 8. Outdated standalone binaries and global node modules in /usr/local
USR_LOCAL_BIN_SUPERSEDED=(
    /usr/local/bin/kubectl
    /usr/local/bin/flux
    /usr/local/bin/fluxv1
    /usr/local/bin/clojure
    /usr/local/bin/clj
    /usr/local/bin/cljstyle
    /usr/local/bin/zprint
    /usr/local/bin/pre-commit
    /usr/local/bin/npx
    /usr/local/bin/yarn
    /usr/local/bin/yarnpkg
    /usr/local/bin/instant-markdown-d
    /usr/local/bin/gcloud
    /usr/local/bin/gsutil
    /usr/local/bin/bq
    /usr/local/lib/node_modules/instant-markdown-d
    /usr/local/lib/node_modules/npx
    /usr/local/lib/node_modules/yarn
)

for bin_path in "${USR_LOCAL_BIN_SUPERSEDED[@]}"; do
    if [ -e "${bin_path}" ] || [ -L "${bin_path}" ]; then
        if [ "${DRY_RUN}" = true ]; then
            log_info "[DRY-RUN] Would remove outdated binary/module: ${bin_path}"
        else
            run_priv rm -rf "${bin_path}"
            log_success "Removed outdated binary/module: ${bin_path}"
        fi
    fi
done

# 9. Optional mise teardown (--uninstall-mise or --all)
if [ "${UNINSTALL_MISE}" = true ]; then
    log_info "Evaluating complete removal of mise..."
    if has_cmd mise; then
        if [ "${DRY_RUN}" = true ]; then
            log_info "[DRY-RUN] Would run 'mise implode --config' to remove mise runtimes and shims:"
            mise implode --dry-run --config 2>/dev/null || true
        else
            log_info "Running 'mise implode --yes --config' to remove mise runtimes and shims..."
            mise implode --yes --config || true
            log_success "mise imploded successfully."
        fi
    fi

    if is_apt_installed mise; then
        if [ "${DRY_RUN}" = true ]; then
            log_info "[DRY-RUN] Would remove mise APT package"
        else
            log_info "Removing mise APT package..."
            run_priv env DEBIAN_FRONTEND=noninteractive apt-get remove -y mise
            run_priv env DEBIAN_FRONTEND=noninteractive apt-get autoremove -y
            log_success "Removed mise APT package."
        fi
    fi

    MISE_PATHS=(
        "${TARGET_HOME}/.local/share/mise"
        "${TARGET_HOME}/.local/state/mise"
        "${TARGET_HOME}/.cache/mise"
        "${TARGET_HOME}/.config/mise"
        "${TARGET_HOME}/.local/bin/mise"
        "/usr/local/bin/mise"
        "/usr/local/share/mise"
        "/etc/apt/sources.list.d/mise.list"
        "/etc/apt/keyrings/mise-archive-keyring.gpg"
    )
    for path in "${MISE_PATHS[@]}"; do
        if [ -e "${path}" ] || [ -L "${path}" ]; then
            if [ "${DRY_RUN}" = true ]; then
                log_info "[DRY-RUN] Would remove leftover mise directory/file: ${path}"
            else
                if [ -w "$(dirname "${path}")" ]; then
                    [ -d "${path}" ] && chmod -R u+w "${path}" 2>/dev/null || true
                    rm -rf "${path}"
                else
                    run_priv rm -rf "${path}" 2>/dev/null || true
                fi
                log_success "Removed mise directory/file: ${path}"
            fi
        fi
    done
fi

# 10. Legacy tool caches
CACHE_REMOVALS=(
    "${TARGET_HOME}/.cache/pip"
    "${TARGET_HOME}/.cache/virtualenv"
)

for cache_path in "${CACHE_REMOVALS[@]}"; do
    if [ -e "${cache_path}" ]; then
        if [ "${DRY_RUN}" = true ]; then
            log_info "[DRY-RUN] Would remove legacy cache directory: ${cache_path}"
        else
            rm -rf "${cache_path}"
            log_success "Removed legacy cache directory: ${cache_path}"
        fi
    fi
done

# 11. Clean APT package cache
if has_cmd apt-get; then
    if [ "${DRY_RUN}" = true ]; then
        log_info "[DRY-RUN] Would clean APT archive cache (apt-get clean)"
    elif can_run_priv; then
        log_info "Cleaning APT archive cache..."
        run_priv apt-get clean
        log_success "APT archive cache cleaned."
    else
        log_warn "Skipping APT archive cache cleanup (requires interactive sudo)."
    fi
fi

# 12. Optional Docker teardown (--uninstall-docker or --all) or opt-in prune (--prune-docker)
if [ "${UNINSTALL_DOCKER}" = true ]; then
    log_info "Evaluating complete removal of Docker..."

    if has_cmd systemctl; then
        if systemctl --user is-active docker >/dev/null 2>&1 || [ -f "${TARGET_HOME}/.config/systemd/user/docker.service" ]; then
            if [ "${DRY_RUN}" = true ]; then
                log_info "[DRY-RUN] Would stop and disable rootless docker service"
            else
                systemctl --user stop docker.service 2>/dev/null || true
                systemctl --user disable docker.service 2>/dev/null || true
                log_success "Rootless docker service stopped and disabled."
            fi
        fi
        if has_cmd dockerd-rootless-setuptool.sh; then
            if [ "${DRY_RUN}" = true ]; then
                log_info "[DRY-RUN] Would run dockerd-rootless-setuptool.sh uninstall"
            else
                dockerd-rootless-setuptool.sh uninstall --force 2>/dev/null || true
                log_success "Rootless dockerd uninstalled."
            fi
        fi
        if systemctl is-active docker >/dev/null 2>&1 || [ -f /lib/systemd/system/docker.service ] || [ -f /etc/systemd/system/docker.service ]; then
            if [ "${DRY_RUN}" = true ]; then
                log_info "[DRY-RUN] Would unmask, stop, and disable system docker and containerd services"
            else
                run_priv systemctl unmask docker.service docker.socket 2>/dev/null || true
                run_priv systemctl stop docker.service docker.socket containerd.service 2>/dev/null || true
                run_priv systemctl disable docker.service docker.socket containerd.service 2>/dev/null || true
                log_success "System docker and containerd services stopped."
            fi
        fi
    fi

    DOCKER_APT_PACKAGES=(
        docker-ce
        docker-ce-cli
        containerd.io
        docker-buildx-plugin
        docker-compose-plugin
        docker-ce-rootless-extras
        docker.io
        docker-doc
        docker-compose
        podman-docker
    )
    INSTALLED_DOCKER_APT=()
    for pkg in "${DOCKER_APT_PACKAGES[@]}"; do
        if is_apt_installed "${pkg}"; then
            INSTALLED_DOCKER_APT+=("${pkg}")
        fi
    done
    if [ "${#INSTALLED_DOCKER_APT[@]}" -gt 0 ]; then
        if [ "${DRY_RUN}" = true ]; then
            log_info "[DRY-RUN] Would purge Docker APT packages: ${INSTALLED_DOCKER_APT[*]}"
        else
            log_info "Purging Docker APT packages: ${INSTALLED_DOCKER_APT[*]}..."
            run_priv env DEBIAN_FRONTEND=noninteractive apt-get purge -y "${INSTALLED_DOCKER_APT[@]}"
            run_priv env DEBIAN_FRONTEND=noninteractive apt-get autoremove -y
            log_success "Docker APT packages purged."
        fi
    fi

    DOCKER_APT_SOURCES=(
        /etc/apt/sources.list.d/docker.list
        /etc/apt/sources.list.d/docker.list.disabled
        /etc/apt/sources.list.d/mise-docker.sources
        /etc/apt/keyrings/docker.asc
        /etc/apt/keyrings/mise-docker.gpg
        /etc/apt/trusted.gpg.d/docker.gpg
    )
    for src in "${DOCKER_APT_SOURCES[@]}"; do
        if [ -e "${src}" ] || [ -L "${src}" ]; then
            if [ "${DRY_RUN}" = true ]; then
                log_info "[DRY-RUN] Would remove Docker APT source/key: ${src}"
            else
                run_priv rm -f "${src}"
                log_success "Removed Docker APT source/key: ${src}"
            fi
        fi
    done

    DOCKER_USER_PATHS=(
        "${TARGET_HOME}/.docker"
        "${TARGET_HOME}/.local/share/docker"
        "${TARGET_HOME}/.local/bin/docker-credential-secretservice"
        "${TARGET_HOME}/.config/systemd/user/docker.service"
    )
    for u_path in "${DOCKER_USER_PATHS[@]}"; do
        if [ -e "${u_path}" ] || [ -L "${u_path}" ]; then
            if [ "${DRY_RUN}" = true ]; then
                log_info "[DRY-RUN] Would remove user Docker file/dir: ${u_path}"
            else
                rm -rf "${u_path}" 2>/dev/null || run_priv rm -rf "${u_path}"
                log_success "Removed user Docker file/dir: ${u_path}"
            fi
        fi
    done

    DOCKER_SYSTEM_DIRS=(
        /var/lib/docker
        /var/lib/containerd
        /etc/docker
        /var/run/docker.sock
    )
    for s_dir in "${DOCKER_SYSTEM_DIRS[@]}"; do
        if [ -e "${s_dir}" ] || [ -L "${s_dir}" ]; then
            if [ "${DRY_RUN}" = true ]; then
                log_info "[DRY-RUN] Would remove system Docker data dir: ${s_dir}"
            else
                run_priv rm -rf "${s_dir}"
                log_success "Removed system Docker data dir: ${s_dir}"
            fi
        fi
    done

    if id -nG "${TARGET_USER}" 2>/dev/null | tr ' ' '\n' | grep -qx 'docker'; then
        if [ "${DRY_RUN}" = true ]; then
            log_info "[DRY-RUN] Would remove user '${TARGET_USER}' from 'docker' group"
        else
            run_priv gpasswd -d "${TARGET_USER}" docker 2>/dev/null || true
            log_success "Removed user '${TARGET_USER}' from 'docker' group."
        fi
    fi
elif [ "${PRUNE_DOCKER}" = true ]; then
    if has_cmd docker && docker info >/dev/null 2>&1; then
        if [ "${DRY_RUN}" = true ]; then
            log_info "[DRY-RUN] Would prune dangling Docker build cache, stopped containers, and networks"
        else
            log_info "Pruning dangling Docker build cache, stopped containers, and networks..."
            docker system prune -f >/dev/null 2>&1 || true
            log_success "Dangling Docker resources pruned."
        fi
    fi
fi

log_success "Cleanup process finished."
