# kjaymiller's .dotfiles

This repo is a collection of dotfiles and scripts that I use to configure my systems.

The dotfiles are configured using [GNU Stow](https://www.gnu.org/software/stow/) with a per-tool package structure for flexible management.

**Primary system:** Fedora Linux with the [niri](https://github.com/YaLTeR/niri) Wayland compositor. A legacy macOS Brewfile is kept under `brewfile/`.

## Installation

### Prerequisites

Install Stow:
```bash
sudo dnf install stow   # Fedora
brew install stow       # macOS
```

### Quick Start

Fork the repo, clone it into `~/.dotfiles`, and cd into the repo directory.

#### Install All Packages
```bash
stow zsh git gh starship tmux zellij nvim bat thefuck \
     mise niri waybar rofi mako wpaperd systemd widgets \
     link-router espanso easyeffects stream
```

#### Install Specific Package Groups

Essential shell setup:
```bash
stow zsh git starship
```

Terminal tools:
```bash
stow tmux zellij nvim bat gh thefuck
```

Desktop (niri / Wayland):
```bash
stow niri waybar rofi mako wpaperd systemd widgets
```

Tools & integrations:
```bash
stow mise link-router espanso easyeffects stream
```

### Bootstrap Scripts

Some setup can't be handled by symlinking alone (fonts, packages, services). Run these after stowing:

```bash
./bootstrap/install-nerd-fonts.sh          # Nerd Fonts (default: JetBrainsMono)
./bootstrap/install-terra-repo.sh          # Terra repo (needed for espanso-wayland)
./bootstrap/espanso.sh                     # espanso install + Wayland capability + systemd service
mise run bootstrap                         # dnf packages declared in mise config
```

See [bootstrap/README.md](bootstrap/README.md) for details.

### Individual Package Installation

```bash
stow zsh          # Zsh shell configuration
stow git          # Git configuration
stow gh           # GitHub CLI and gh-dash
stow starship     # Starship prompt
stow tmux         # Tmux terminal multiplexer
stow zellij       # Zellij terminal multiplexer
stow nvim         # Neovim (LazyVim) editor
stow bat          # Bat syntax highlighter (Catppuccin themes)
stow thefuck      # Command corrector
stow mise         # mise tool version manager
stow niri         # niri Wayland compositor (config + keybinds)
stow waybar       # Waybar status bar + status scripts
stow rofi         # Rofi launcher themes (launcher, menus, link-router)
stow mako         # Mako notification daemon
stow wpaperd      # wpaperd wallpaper daemon
stow systemd      # User systemd units (clipse, espanso, wpaperd, openrouter-spend timer)
stow widgets      # Desktop widgets & rofi menus (deskcal, openrouter-spend, wifi/ts menus)
stow link-router  # Route links to browsers by source app (rofi picker, Mod+Shift+B toggle)
stow espanso      # Text expander snippets
stow easyeffects  # EasyEffects Dolby presets (output + impulse responses)
stow stream       # Broadcast/streaming setup (butt + desktop launcher)
stow brewfile     # macOS Homebrew bundle file
```

### Uninstalling Packages

To remove symlinks for a specific package:
```bash
stow -D package-name
```

To remove all packages:
```bash
stow -D zsh git gh starship tmux zellij nvim bat thefuck \
        mise niri waybar rofi mako wpaperd systemd widgets \
        link-router espanso easyeffects stream
```

## Package Structure

Each tool has its own directory containing the dotfiles that will be symlinked to your home directory. This allows you to:
- Install only the tools you need
- Update individual tool configurations independently
- Share specific configurations with others
- Keep your dotfiles organized and maintainable

Layout follows the stow convention: config lives under `<package>/.config/...`, scripts under `<package>/.local/bin/...`, etc.

## Non-stow contents

- `bootstrap/` — system setup scripts (fonts, Terra repo, espanso)
- `zsh-plugins/` — vendored zsh plugins, sourced from `.zshrc`
- `inkling2-mini/` — local GGUF model files + huggingface cache metadata
- `docs/` — design notes and plans (e.g. [dolby-atmos-plan.md](docs/dolby-atmos-plan.md))
- `fnox/`, `gitconfig/` — placeholders / legacy leftovers

## systemd user units

`systemd/` ships user units that are enabled via the stowed `default.target.wants/` and `timers.target.wants/` symlinks:

| Unit | Purpose |
|------|---------|
| `clipse.service` | Clipse clipboard manager daemon |
| `espanso.service` | espanso text expander |
| `wpaperd.service` | Wallpaper daemon (tied to graphical-session.target) |
| `openrouter-spend.service` + `.timer` | Regenerates the OpenRouter spend dashboard every 5 minutes |
