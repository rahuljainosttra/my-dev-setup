### Installation

Neovim (`0.12.6`), its runtime dependencies, `~/.config/nvim` symlink, and headless `vim.pack` plugin compilation are managed by the root `my-dev-setup` bootstrap:

```bash
# Full setup or targeted Neovim setup from repo root
./setup.sh --dotfiles --tools --nvim
```

### Clojure / Frontend LSP

Add `.lsp/config.edn` relative to your Clojure project root:

```edn
{:source-paths #{"src" "test"}}
```
