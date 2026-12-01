# My Development Environment Setup

An idempotent, declarative bootstrap configuration and dotfiles manager for setting up a complete Linux (Ubuntu 24.04 LTS+) workstation using [`mise`](https://mise.jdx.dev/).

---

## 🛠 Features

- **Whole-Machine Declarative Bootstrap**: Fully automated workstation setup via `mise bootstrap` or `./setup.sh`.
- **System Packages**: Installs build essentials, compilation libraries, and core CLI utilities (`curl`, `git`, `zsh`, `ca-certificates`, `libncurses-dev`, etc.) declaratively via `[bootstrap.packages]`.
- **Rootless Docker CE**: Automated configuration of official Docker APT repository (`[bootstrap.apt.sources.docker]`), rootless extras (`docker-ce-rootless-extras`, `uidmap`, `dbus-user-session`), masking of rootful `docker.service`/`docker.socket` (`[bootstrap.services]`), `secretservice` credential helper, and user-scoped `docker.service`.
- **Shell & Prompt**: Configures `zsh` as default shell (`[bootstrap.user]`), clones Oh My Zsh, Powerlevel10k theme, and custom plugins (`zsh-syntax-highlighting`, `zsh-vi-mode`) declaratively.
- **Nerd Fonts**: Downloads and installs **MesloLGS NF** to `~/.local/share/fonts/NerdFonts` for terminal & Neovim icons via `mise run fonts`.
- **Obsidian**: Installs Obsidian note-taking app non-root via Flatpak (`--user`) from Flathub with a CLI shim (`~/.local/bin/obsidian`) via `mise run obsidian`.
- **Single-Source `mise` Tool Manager**: Manages language runtimes (**Go**, **Node.js**, **Python**, **Java**) and CLI tools (**Neovim**, **Tmux**, **Clojure**, **kubectl**, **Terraform**, **Helm**, **Spectral**, etc.) from a single source of truth in `dotfiles/.config/mise/config.toml`.
- **Headless Plugin Initialization**: Automatically installs Tmux plugins via TPM (`mise run tmux-plugins`) and compiles/initializes Neovim `0.12` plugins headlessly (`mise run nvim-plugins`).
- **Safe Dotfiles & Agent Settings**: Declarative symlinking via `[dotfiles]`, non-destructive `jq` deep-merge for `~/.gemini/antigravity-cli/settings.json`, and separate local Git identity in `~/.gitconfig.local`.

---

## 📁 Repository Structure

```
.
├── mise.toml                # Workstation bootstrap config: [bootstrap], [dotfiles], task orchestration
├── setup.sh                 # Master setup orchestrator (runs mise bootstrap by default)
├── README.md                # Documentation
├── scripts/
│   └── cleanup-legacy.sh    # Safe cleanup of legacy packages/asdf/pipx superseded by mise
└── dotfiles/
    ├── .zshrc               # Zsh shell configuration
    ├── .p10k.zsh            # Powerlevel10k prompt configuration
    ├── .tmux.conf           # Tmux configuration
    ├── TMUX_KEYBINDINGS.md  # Tmux shortcuts cheatsheet
    ├── .gitconfig           # Base Git configuration (includes ~/.gitconfig.local)
    ├── AGENTS.md            # Global AI coding agent instructions
    ├── .docker/
    │   └── config.json      # Baseline rootless Docker client config
    ├── .gemini/
    │   └── antigravity-cli/
    │       └── settings.json # Baseline Antigravity CLI permissions & preferences
    └── .config/
        ├── mise/
        │   └── config.toml  # Single source of truth: [tools], shared [tasks], [settings]
        └── nvim/            # Neovim 0.12 configuration
            └── KEYBINDINGS.md # Neovim shortcuts cheatsheet
```

---

## 🚀 Quickstart

### Method A: Single Command via `mise bootstrap --from` (Recommended)
On any clean Ubuntu machine:
```bash
# 1. Install mise CLI
curl -fsSL https://mise.run | sh

# 2. Bootstrap the entire workstation directly from the repository
~/.local/bin/mise bootstrap --from https://github.com/rahuljainosttra/my-dev-setup.git --config-dir dotfiles/.config/mise
```

> **One-liner:**
> ```bash
> curl -fsSL https://mise.run | sh && ~/.local/bin/mise bootstrap --from https://github.com/rahuljainosttra/my-dev-setup.git --config-dir dotfiles/.config/mise
> ```

### Method B: Clone and Run `./setup.sh`
```bash
git clone https://github.com/rahuljainosttra/my-dev-setup.git ~/trioptima/codebase/my-dev-setup
cd ~/trioptima/codebase/my-dev-setup
./setup.sh
```
`./setup.sh` configures corporate CA certificates if `~/cacerts/cabundle.pem` is present, installs `curl`/`mise` if missing, keeps `sudo` alive, and executes `mise bootstrap --yes --force-dotfiles`.

---

## 🔍 Inspecting Bootstrap State

Because the environment is declared in `mise.toml` and `dotfiles/.config/mise/config.toml`, you can inspect and preview state at any time without making changes:

```bash
# Preview what would be created or modified
./setup.sh --plan

# View real-time convergence status of packages, services, repos, dotfiles, user shell, and tools
./setup.sh --status

# Simulate a full bootstrap run without applying changes
./setup.sh --dry-run
```

---

## 🎯 Modular Execution

You can run individual modules (and combine `--packages`, `--dotfiles`, `--tools`, and task flags) using `./setup.sh`:

| Flag | Description |
|------|-------------|
| `./setup.sh` / `./setup.sh --all` | Run complete end-to-end declarative bootstrap (default) |
| `./setup.sh --plan` | Preview planned resource changes without applying (`mise bootstrap plan`) |
| `./setup.sh --status` | Show current convergence status (`mise bootstrap status`) |
| `./setup.sh --dry-run` | Simulate bootstrap execution without applying changes (`mise bootstrap --dry-run`) |
| `./setup.sh --packages` | Install system APT packages & configure rootless Docker (`--only packages,services`) |
| `./setup.sh --dotfiles` | Symlink dotfiles and merge agent settings (`--only dotfiles --force-dotfiles`) |
| `./setup.sh --tools` | Install developer runtimes and CLI tools (`--only tools`) |
| `./setup.sh --fonts` | Download and install Nerd Fonts (`mise run fonts`) |
| `./setup.sh --obsidian` | Install Obsidian non-root via Flatpak (`mise run obsidian`) |
| `./setup.sh --tmux` | Install Tmux plugins headlessly via TPM (`mise run tmux-plugins`) |
| `./setup.sh --nvim` | Initialize Neovim plugins headlessly (`mise run nvim-plugins`) |
| `./setup.sh --help` | Display help and usage options |

### 🧹 Standalone Legacy Cleanup

To safely clean up legacy system packages (APT, Snap, `asdf`, `pipx`, `/usr/local/bin`) superseded by `mise` (preserving your active `mise` and Docker installations by default):

```bash
# Preview what would be removed
./scripts/cleanup-legacy.sh --dry-run

# Run safe legacy cleanup (keeps mise and Docker intact)
./scripts/cleanup-legacy.sh

# Optionally prune stopped Docker containers and dangling build cache
./scripts/cleanup-legacy.sh --prune-docker

# Preview or execute complete removal of mise (--yes skips interactive confirmation)
./scripts/cleanup-legacy.sh --uninstall-mise --dry-run
./scripts/cleanup-legacy.sh --uninstall-mise

# Preview or execute complete removal of Docker CE, rootless service, containers, and data
./scripts/cleanup-legacy.sh --uninstall-docker --dry-run
./scripts/cleanup-legacy.sh --uninstall-docker

# Preview or execute full teardown (legacy packages + mise + Docker)
./scripts/cleanup-legacy.sh --all --dry-run
./scripts/cleanup-legacy.sh --all
```

---

## ⌨️ Shortcuts & Cheatsheets

- 📄 [Neovim Shortcuts Cheatsheet](dotfiles/.config/nvim/KEYBINDINGS.md) - Leader mappings (`<Space>`), LSP, Telescope, NvimTree, Gitsigns, and splits navigation.
- 📄 [Tmux Shortcuts Cheatsheet](dotfiles/TMUX_KEYBINDINGS.md) - Prefix keys (`Ctrl-b`), pane splitting/resizing, Vi copy mode, and window management.

---

## 🔗 Dotfiles & Symlinks

Dotfiles are declared in `[dotfiles]` within `mise.toml`:
- Symlinked directly to `$HOME`:
  - `~/.zshrc` -> `dotfiles/.zshrc`
  - `~/.p10k.zsh` -> `dotfiles/.p10k.zsh`
  - `~/.tmux.conf` -> `dotfiles/.tmux.conf`
  - `~/.gitconfig` -> `dotfiles/.gitconfig`
  - `~/.config/nvim` -> `dotfiles/.config/nvim`
  - `~/.config/mise/config.toml` -> `dotfiles/.config/mise/config.toml`
  - `~/.gemini/GEMINI.md` & `~/.AGENTS.md` -> `dotfiles/AGENTS.md`
- `~/.gemini/antigravity-cli/settings.json` is seeded/merged via `jq` in `post-dotfiles` so runtime UI/CLI setting changes are preserved without breaking symlink status.
- Git credentials (`user.name` and `user.email`) are saved to `~/.gitconfig.local` and never committed to this repository.
- Private machine-specific shell overrides and tokens can be placed in `~/.zshrc.local` (automatically sourced by `~/.zshrc`).
- Tmux Plugin Manager (`tpm`) is declared in `[bootstrap.repos]` and cloned to `~/.tmux/plugins/tpm`.

---

## 🔄 Post-Installation Steps

1. **Activate Zsh**:
   ```bash
   exec zsh
   ```
2. **Verify Rootless Docker**:
   ```bash
   docker context show && docker info
   ```
3. **Configure Terminal Font**:
   Set your terminal font to **MesloLGS NF** in your terminal preferences.
4. **Launch Neovim & Obsidian**:
   ```bash
   nvim
   obsidian
   ```
