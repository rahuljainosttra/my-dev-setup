# My Development Environment Setup

An idempotent, declarative bootstrap configuration and dotfiles manager for setting up a complete Linux (Ubuntu 24.04 LTS+) workstation using [`mise`](https://mise.jdx.dev/).

---

## 🛠 Features

- **Day-0 + Day-2 Workflow**: Zero-dependency `./setup.sh` for clean machines (before `make` or `mise` exist) + ergonomic `Makefile` for modular Day-2 operations (`make sync`, `make status`, `make plan`, `make update`, `make clean`).
- **System Packages**: Installs build essentials, compilation libraries, and core CLI utilities (`curl`, `git`, `zsh`, `ca-certificates`, `libncurses-dev`, etc.) declaratively via `[bootstrap.packages]`.
- **Rootless Docker CE**: Automated configuration of official Docker APT repository (`[bootstrap.apt.sources.docker]`), rootless extras (`docker-ce-rootless-extras`, `uidmap`, `dbus-user-session`), masking of rootful `docker.service`/`docker.socket` (`[bootstrap.services]`), `secretservice` credential helper, and user-scoped `docker.service`.
- **Shell & Prompt**: Configures `zsh` as default shell (`[bootstrap.user]`), clones Oh My Zsh, Powerlevel10k theme, and custom plugins (`zsh-syntax-highlighting`, `zsh-vi-mode`) declaratively.
- **Nerd Fonts**: Downloads and installs **MesloLGS NF** to `~/.local/share/fonts/NerdFonts` for terminal & Neovim icons via `make fonts` (`mise run fonts`).
- **Obsidian**: Installs Obsidian note-taking app non-root via Flatpak (`--user`) from Flathub with a CLI shim (`~/.local/bin/obsidian`) via `make obsidian` (`mise run obsidian`).
- **Single-Source `mise` Tool Manager**: Manages language runtimes (**Go**, **Node.js**, **Python**, **Java**) and CLI tools (**Neovim**, **Tmux**, **Clojure**, **kubectl**, **Terraform**, **Helm**, **Spectral**, etc.) from a single source of truth in `dotfiles/.config/mise/config.toml`.
- **Headless Plugin Initialization**: Automatically installs Tmux plugins via TPM (`make tmux`) and compiles/initializes Neovim `0.12` plugins headlessly (`make nvim`).
- **Safe Dotfiles & Agent Settings**: Declarative symlinking via `[dotfiles]`, non-destructive `jq` deep-merge for `~/.gemini/antigravity-cli/settings.json`, and separate local Git identity in `~/.gitconfig.local`.

---

## 📁 Repository Structure

```
.
├── setup.sh                 # Minimal zero-dependency Day-0 bootstrapper (installs curl/make/mise)
├── Makefile                 # Ergonomic Day-2 task runner (status, plan, modular targets, cleanup)
├── mise.toml                # Workstation bootstrap config: [bootstrap], [dotfiles], task orchestration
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

## 🚀 Quickstart (Day-0 Bootstrap)

### Method A: Clone and Run `./setup.sh` (Works before `make` or `mise` exist)
```bash
git clone https://github.com/rahuljainosttra/my-dev-setup.git ~/trioptima/codebase/my-dev-setup
cd ~/trioptima/codebase/my-dev-setup
./setup.sh
```
`./setup.sh` configures corporate CA certificates if `~/cacerts/cabundle.pem` is present, installs `curl`/`make`/`mise` if missing, keeps `sudo` alive, and executes `mise bootstrap --yes --force-dotfiles`.

### Method B: Single Command via `mise bootstrap --from` (No Git Clone Needed)
```bash
curl -fsSL https://mise.run | sh && ~/.local/bin/mise bootstrap --from https://github.com/rahuljainosttra/my-dev-setup.git --config-dir dotfiles/.config/mise
```

---

## 🎯 Day-2 Operations (`Makefile`)

Run `make` (or `make help`) to list all available targets. Targets can be chained (e.g. `make packages tools` or `make dotfiles nvim`):

| Command | Description |
|---------|-------------|
| `make` / `make help` | Show available Make targets |
| `make bootstrap` | Run complete end-to-end declarative bootstrap (delegates to `./setup.sh`) |
| `make plan` | Preview planned resource changes without applying (`mise bootstrap plan`) |
| `make status` | Show current convergence status (`mise bootstrap status`) |
| `make dry-run` | Simulate bootstrap execution without applying changes (`./setup.sh --dry-run`) |
| `make sync` | Sync user-space repos, dotfiles & tools with `mise` config and prune unused versions |
| `make sync-dry` | Preview user-space `mise` config sync and unused tool pruning (`--dry-run`) |
| `make update` | Refresh repos and upgrade installed packages & tools (`--update --upgrade`) |
| `make packages` | Install system APT packages & configure rootless Docker (`--only packages,services`) |
| `make dotfiles` | Symlink dotfiles and merge agent settings (`--only dotfiles --force-dotfiles`) |
| `make tools` | Install developer runtimes and CLI tools (`--only tools`) |
| `make fonts` | Download and install Nerd Fonts (`mise run fonts`) |
| `make obsidian` | Install Obsidian non-root via Flatpak (`mise run obsidian`) |
| `make tmux` | Install Tmux plugins headlessly via TPM (`mise run tmux-plugins`) |
| `make nvim` | Initialize Neovim plugins headlessly (`mise run nvim-plugins`) |
| `make clean-dry` | Preview legacy package/asdf/pipx cleanup (`cleanup-legacy.sh --dry-run`) |
| `make clean` | Run safe legacy cleanup (preserves active `mise` and Docker) |
| `make clean-all` | Full teardown of legacy packages, `mise`, and Docker (prompts for confirmation) |

> Pass extra flags to underlying commands via `ARGS="..."` (e.g., `make clean ARGS="--prune-docker"`), or pass `ALLOW_ROOT=1` inside root containers/CI.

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
