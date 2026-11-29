#!/usr/bin/env bash
# Idempotent espanso setup for Fedora/Wayland.
# Covers everything that isn't the dnf install itself:
#   1. Terra repo check (espanso-wayland isn't in Fedora's repos)
#   2. dnf install espanso-wayland (skipped if already present)
#   3. Wayland capability for text injection under niri
#   4. systemd user service registration + start
# Run with: mise run espanso   (or ./bootstrap/espanso.sh)
set -euo pipefail

err() { echo "error: $*" >&2; exit 1; }

command -v dnf >/dev/null || err "dnf not found — this script is Fedora-only"

# 1. Terra repo (needed for espanso-wayland)
if ! dnf repolist 2>/dev/null | grep -qi '^terra'; then
    echo "==> Terra repo missing; adding it"
    "$HOME/.dotfiles/bootstrap/install-terra-repo.sh"
fi

# 2. Package install (idempotent)
if ! rpm -q espanso-wayland >/dev/null 2>&1; then
    echo "==> Installing espanso-wayland"
    sudo dnf install -y espanso-wayland
else
    echo "==> espanso-wayland already installed ($(rpm -q espanso-wayland))"
fi

ESPANSO="$(command -v espanso)" || err "espanso not on PATH after install"

# 3. Wayland capability (rpm may or may not set it; ensure it's there)
if [ "$(getcap "$ESPANSO" 2>/dev/null)" != "${ESPANSO} cap_dac_override=ep" ]; then
    echo "==> Granting Wayland capability to $ESPANSO"
    sudo setcap 'cap_dac_override+p' "$ESPANSO"
else
    echo "==> Capability already set on $ESPANSO"
fi

# 4. systemd user service (register is idempotent; start only if not active)
systemctl --user cat espanso.service >/dev/null 2>&1 \
    || { echo "==> Registering systemd user service"; "$ESPANSO" service register; }

if [ "$(systemctl --user is-active espanso.service 2>/dev/null)" != "active" ]; then
    echo "==> Starting espanso.service"
    systemctl --user restart espanso.service
fi
sleep 2
systemctl --user is-active espanso.service >/dev/null \
    || { "$ESPANSO" log | tail -10 >&2; err "espanso.service failed to start — see log above"; }

echo "==> espanso is running. Verify: espanso status"
