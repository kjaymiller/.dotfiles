# bootstrap

System setup scripts that run outside of GNU Stow (things that can't just be symlinked).

## Nerd Fonts

Installs a Nerd Font of your choice (default: **JetBrainsMono**).

- **macOS**: `brew install --cask font-jetbrainsmono-nerd-font`
- **Linux**: downloads the font tarball from [nerd-fonts releases](https://github.com/ryanoasis/nerd-fonts/releases) into `~/.local/share/fonts` and refreshes the font cache

```bash
./bootstrap/install-nerd-fonts.sh                 # JetBrainsMono (default)
./bootstrap/install-nerd-fonts.sh FiraCode        # any font name from the releases page
NERD_FONTS_VERSION=v3.3.0 ./bootstrap/install-nerd-fonts.sh Hack  # pin a version
```

Verify:

```bash
fc-list | grep -i nerd
```

## Terra Repo

One-time setup that adds the [Terra repo](https://terra.fyralabs.com) (Fedora). Needed for packages not in Fedora's repos — e.g. `espanso-wayland`.

```bash
./bootstrap/install-terra-repo.sh   # prompts for sudo; no-op if Terra is already configured
```

## espanso

Idempotent espanso setup for Fedora/Wayland. Covers everything that isn't the symlink itself:

1. Terra repo check (espanso-wayland isn't in Fedora's repos)
2. `dnf install espanso-wayland` (skipped if already present)
3. Wayland capability for text injection under niri
4. systemd user service registration + start

```bash
mise run espanso           # or:
./bootstrap/espanso.sh
```

## dnf packages (via mise)

System packages are declared in `mise/.config/mise/config.toml` under `[bootstrap.packages]` (dnf packages for the niri desktop, build deps for wpaperd, audio/streaming tools, etc.). Run `mise run bootstrap` to install them.
