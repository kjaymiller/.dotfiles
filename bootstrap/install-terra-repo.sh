#!/usr/bin/env bash
# One-time setup: add the Terra repo (https://terra.fyralabs.com).
# Needed for packages not in Fedora's repos, e.g. espanso-wayland.
# Run with: ./install-terra-repo.sh   (will prompt for sudo)
set -euo pipefail

if dnf repolist 2>/dev/null | grep -qi '^terra'; then
    echo "Terra repo already configured."
    exit 0
fi

echo "Adding Terra repo..."
sudo dnf install -y --nogpgcheck \
    --repofrompath 'terra,https://repos.fyralabs.com/terra$releasever' \
    terra-release

echo "Done. You can now install Terra packages, e.g.:"
echo "  sudo dnf install espanso-wayland"
echo ""
echo "Note: after installing espanso, grant the Wayland capability:"
echo "  sudo setcap 'cap_dac_override+p' \$(which espanso)"
