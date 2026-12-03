# Makefile - Day-2 workstation tasks & modular runner (Day-0 bootstrap lives in ./setup.sh)

SHELL         := /usr/bin/env bash
.SHELLFLAGS   := -euo pipefail -c
.DEFAULT_GOAL := help

ALLOW_ROOT ?= 0
ARGS       ?=

export PATH := $(HOME)/.local/bin:$(PATH)

# Auto-load corporate CA bundle if present
CA_BUNDLE := $(HOME)/cacerts/cabundle.pem
ifneq ($(wildcard $(CA_BUNDLE)),)
export SSL_CERT_FILE       := $(CA_BUNDLE)
export NODE_EXTRA_CA_CERTS := $(CA_BUNDLE)
export CURL_CA_BUNDLE      := $(CA_BUNDLE)
export GIT_SSL_CAINFO      := $(CA_BUNDLE)
export REQUESTS_CA_BUNDLE  := $(CA_BUNDLE)
export PIP_CERT            := $(CA_BUNDLE)
export UV_CA_BUNDLE        := $(CA_BUNDLE)
export HTTPLIB2_CA_CERTS   := $(CA_BUNDLE)
endif

ifeq ($(wildcard $(HOME)/.config/mise/config.toml),)
export MISE_CONFIG_DIR := $(CURDIR)/dotfiles/.config/mise
endif

export MISE_CONFIG_ROOT := $(CURDIR)

MISE := mise -C "$(CURDIR)"

.PHONY: help all bootstrap plan status dry-run sync sync-dry update \
        packages dotfiles tools fonts obsidian tmux nvim \
        clean-dry clean clean-all check-not-root

help: ## Show available Make targets
	@printf "\033[1;34mPersonal Dev Setup (Ubuntu 24.04+ / Rootless Docker / mise)\033[0m\n\n"
	@printf "\033[1mDay-0 Bootstrap:\033[0m ./setup.sh  (or 'make bootstrap')\n"
	@printf "\033[1mDay-2 Usage:\033[0m     make <TARGET> [ARGS=\"...\"] [ALLOW_ROOT=1]\n\n"
	@awk 'BEGIN {FS = ":.*##"} /^[a-zA-Z0-9_-]+:.*##/ {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)

check-not-root:
	@if [ "$$EUID" -eq 0 ] && [ "$(ALLOW_ROOT)" != "1" ]; then \
		printf "\033[1;31m[ERROR]\033[0m Do not run 'sudo make'. Run as your normal user (or pass ALLOW_ROOT=1).\n" >&2; \
		exit 1; \
	fi

all: bootstrap

bootstrap: ## Run full declarative workstation setup (delegates to ./setup.sh)
	@ALLOW_ROOT="$(ALLOW_ROOT)" "$(CURDIR)/setup.sh" $(ARGS)

plan: check-not-root ## Preview planned bootstrap resource changes
	@$(MISE) bootstrap plan $(ARGS)

status: check-not-root ## Show current convergence status of all configured parts
	@$(MISE) bootstrap status $(ARGS)

dry-run: check-not-root ## Simulate full bootstrap execution without applying changes
	@ALLOW_ROOT="$(ALLOW_ROOT)" "$(CURDIR)/setup.sh" --dry-run $(ARGS)

sync: check-not-root ## Sync repos, dotfiles & tools with mise config and prune unused versions
	@mise trust --quiet "$(CURDIR)/mise.toml" >/dev/null 2>&1 || true
	@mise trust --quiet "$(CURDIR)/dotfiles/.config/mise/config.toml" >/dev/null 2>&1 || true
	@$(MISE) bootstrap --only repos,dotfiles,tools --force-dotfiles --prune-dotfiles --yes $(ARGS)
	@case " $(ARGS) " in *" -n "*|*" --dry-run "*) $(MISE) prune --dry-run ;; *) $(MISE) prune --yes ;; esac

sync-dry: check-not-root ## Preview mise config sync & unused tool pruning (--dry-run)
	@$(MISE) bootstrap --only repos,dotfiles,tools --force-dotfiles --prune-dotfiles --dry-run $(ARGS)
	@$(MISE) prune --dry-run

update: check-not-root ## Refresh repos and upgrade installed packages & tools
	@if [ "$$EUID" -ne 0 ] && command -v sudo >/dev/null 2>&1; then sudo -v; fi
	@$(MISE) bootstrap --update --upgrade --yes $(ARGS)

packages: check-not-root ## Install system APT packages & configure rootless Docker
	@if [ "$$EUID" -ne 0 ] && command -v sudo >/dev/null 2>&1; then sudo -v; fi
	@$(MISE) bootstrap --only packages,services --yes $(ARGS)

dotfiles: check-not-root ## Symlink dotfiles and merge Antigravity CLI settings
	@$(MISE) bootstrap --only dotfiles --force-dotfiles --yes $(ARGS)

tools: check-not-root ## Install developer runtimes and CLI tools
	@$(MISE) bootstrap --only tools --yes $(ARGS)

fonts: check-not-root ## Install MesloLGS NF terminal fonts
	@$(MISE) run fonts $(ARGS)

obsidian: check-not-root ## Install Obsidian via Flatpak (--user)
	@$(MISE) run obsidian $(ARGS)

tmux: check-not-root ## Install Tmux plugins headlessly via TPM
	@$(MISE) run tmux-plugins $(ARGS)

nvim: check-not-root ## Bootstrap Neovim plugins headlessly
	@$(MISE) run nvim-plugins $(ARGS)

clean-dry: check-not-root ## Preview legacy package/asdf/pipx cleanup (--dry-run)
	@"$(CURDIR)/scripts/cleanup-legacy.sh" --dry-run $(ARGS)

clean: check-not-root ## Run safe legacy cleanup (preserves mise and Docker)
	@"$(CURDIR)/scripts/cleanup-legacy.sh" $(ARGS)

clean-all: check-not-root ## Full teardown of legacy packages, mise, and Docker
	@"$(CURDIR)/scripts/cleanup-legacy.sh" --all $(ARGS)
