#!/usr/bin/env bash
# Idempotent installer for the rofi browser-URL launcher + favs/wytchr integration.
#
# Sets up everything needed to get the active tab's URL/og:meta from the
# focused Zen or Chrome window into Super+Space, with save-to-favs and
# wytchr-subscribe actions:
#   1. symlinks for the widget scripts into ~/.local/bin
#   2. python venv (~/.cache/cdp-venv) with websockets for browser-meta.py
#   3. Chrome desktop override: --user-data-dir symlink trick + CDP port 9222
#      (Chrome >=136 blocks remote debugging on the default profile dir)
#   4. Zen desktop override + devtools prefs in every profile (BiDi port 9223)
#   5. credential files (~/.config/favs/api-key, ~/.config/wytchr/token)
#      — prompted for if missing; existing files are never touched
#   6. niri Mod+Space bind → rofi-launcher (only patched if still the old form)
#
# Run with: mise run browser-url-launcher   (or ./bootstrap/browser-url-launcher.sh)
set -euo pipefail

DOTFILES="${DOTFILES:-$HOME/.dotfiles}"
WIDGETS="$DOTFILES/widgets/.local/bin"
err() { echo "error: $*" >&2; exit 1; }
[ -d "$DOTFILES" ] || err "dotfiles not found at $DOTFILES"

# --- 1. script symlinks ------------------------------------------------------
mkdir -p "$HOME/.local/bin"
for s in browser-meta.py rofi-launcher rofi-web favs-add wytchr-add; do
    [ -f "$WIDGETS/$s" ] || err "$WIDGETS/$s missing"
    ln -sfn "../../.dotfiles/widgets/.local/bin/$s" "$HOME/.local/bin/$s"
    chmod +x "$WIDGETS/$s"
done
echo "==> script symlinks in ~/.local/bin done"

# --- 2. python venv with websockets (BiDi/CDP client) ------------------------
VENV="$HOME/.cache/cdp-venv"
if [ -x "$VENV/bin/python" ] && "$VENV/bin/python" -c "import websockets" 2>/dev/null; then
    echo "==> $VENV already has websockets"
else
    echo "==> creating $VENV with websockets"
    if command -v uv >/dev/null; then
        uv venv "$VENV" >/dev/null
        uv pip install --python "$VENV/bin/python" websockets >/dev/null
    else
        python3 -m venv "$VENV"
        "$VENV/bin/pip" install --quiet websockets
    fi
fi
# keep the shebang pointed at the venv (repo file, rewritten in place)
venv_shebang="#!$VENV/bin/python"
if [ "$(head -1 "$WIDGETS/browser-meta.py")" != "$venv_shebang" ]; then
    sed -i "1s|.*|$venv_shebang|" "$WIDGETS/browser-meta.py"
    echo "==> browser-meta.py shebang -> $venv_shebang"
fi

# --- 3. Chrome: user-data-dir symlink + desktop override ---------------------
CHROME_APP_ID="com.google.Chrome"
CHROME_CFG="$HOME/.var/app/$CHROME_APP_ID/config"
CHROME_SYMLINK="$CHROME_CFG/chrome-cdp"          # symlink to the real profile
CHROME_SYS_DESKTOP="/var/lib/flatpak/exports/share/applications/$CHROME_APP_ID.desktop"
CHROME_DESKTOP="$HOME/.local/share/applications/$CHROME_APP_ID.desktop"

[ -d "$CHROME_CFG/google-chrome" ] || echo "warn: Chrome profile dir not found yet ($CHROME_CFG/google-chrome) — it is created on first Chrome launch" >&2
[ -L "$CHROME_SYMLINK" ] || { ln -sfn google-chrome "$CHROME_SYMLINK"; echo "==> created $CHROME_SYMLINK -> google-chrome"; }

if [ -f "$CHROME_SYS_DESKTOP" ]; then
    mkdir -p "$HOME/.local/share/applications"
    if ! grep -q "remote-debugging-port=9222" "$CHROME_DESKTOP" 2>/dev/null; then
        sed 's|^Exec=\(.*'"$CHROME_APP_ID"'\) @@u %U @@|Exec=\1 --user-data-dir='"$HOME"'/.var/app/'"$CHROME_APP_ID"'/config/chrome-cdp --remote-debugging-port=9222 @@u %U @@|' \
            "$CHROME_SYS_DESKTOP" > "$CHROME_DESKTOP"
        echo "==> wrote $CHROME_DESKTOP (CDP on 9222)"
    else
        echo "==> $CHROME_DESKTOP already has the debug flags"
    fi
else
    echo "warn: $CHROME_SYS_DESKTOP not found — is Chrome installed as a flatpak?" >&2
fi

# --- 4. Zen: prefs in every profile + desktop override -----------------------
ZEN_APP_ID="app.zen_browser.zen"
ZEN_SYS_DESKTOP="/var/lib/flatpak/exports/share/applications/$ZEN_APP_ID.desktop"
ZEN_DESKTOP="$HOME/.local/share/applications/$ZEN_APP_ID.desktop"

for prof in "$HOME/.var/app/$ZEN_APP_ID/.zen"/*/; do
    [ -d "$prof" ] || continue
    [ -f "$prof/prefs.js" ] || continue   # skip non-profile dirs (e.g. Profile Groups)
    if grep -q "devtools.debugger.remote-enabled" "$prof/user.js" 2>/dev/null; then
        echo "==> $(basename "$prof"): prefs already set"
    else
        printf 'user_pref("devtools.debugger.remote-enabled", true);\nuser_pref("devtools.debugger.force-local", true);\n' >> "$prof/user.js"
        echo "==> $(basename "$prof"): added remote-debugging prefs to user.js"
    fi
done

if [ -f "$ZEN_SYS_DESKTOP" ]; then
    mkdir -p "$HOME/.local/share/applications"
    if ! grep -q "remote-debugging-port 9223" "$ZEN_DESKTOP" 2>/dev/null; then
        sed 's|^Exec=\(.*'"$ZEN_APP_ID"'\) @@u %u @@|Exec=\1 --remote-debugging-port 9223 @@u %u @@|' \
            "$ZEN_SYS_DESKTOP" > "$ZEN_DESKTOP"
        echo "==> wrote $ZEN_DESKTOP (BiDi on 9223)"
    else
        echo "==> $ZEN_DESKTOP already has the debug flag"
    fi
else
    echo "warn: $ZEN_SYS_DESKTOP not found — is Zen installed as a flatpak?" >&2
fi

# --- 5. credentials (prompt only if missing; never overwrite) ----------------
mkdir -p -m 700 "$HOME/.config/favs" "$HOME/.config/wytchr"
read_secret() { # $1=dest file $2=label $3=prompt
    if [ -s "$1" ]; then
        echo "==> $2 already configured ($1)"
        return
    fi
    echo "==> $2 needed"
    read -rsp "$3 (input hidden, empty to skip): " v; echo
    if [ -n "$v" ]; then
        printf '%s' "$v" > "$1"; chmod 600 "$1"
        echo "==> saved to $1"
    else
        echo "warn: skipped — save it later:  printf '%s' 'KEY' > $1 && chmod 600 $1" >&2
    fi
}
read_secret "$HOME/.config/favs/api-key"   "all-my-favs API key" "AMF api key"
read_secret "$HOME/.config/wytchr/token"   "wytchr API_TOKEN"    "wytchr token"

# --- 6. niri Mod+Space bind ---------------------------------------------------
NIRI_CONFIG="$DOTFILES/niri/.config/niri/config.kdl"
if grep -q 'spawn "/home/kjaymiller/.local/bin/rofi-launcher"' "$NIRI_CONFIG" 2>/dev/null || \
   grep -q "rofi-launcher" "$NIRI_CONFIG" 2>/dev/null; then
    echo "==> niri Mod+Space already spawns rofi-launcher"
else
    python3 - "$NIRI_CONFIG" <<'EOF'
import re, sys
p = sys.argv[1]
src = open(p).read()
new = '    Mod+Space hotkey-overlay-title="Launcher: rofi (apps/files/web/audio)" { spawn "/home/kjaymiller/.local/bin/rofi-launcher"; }'
src2, n = re.subn(r'    Mod\+Space hotkey-overlay-title="Launcher: rofi \(apps/files/web/audio\)" \{[^}]*\}; \}', new, src)
open(p, "w").write(src2)
print(f"==> patched Mod+Space bind ({n} occurrence)")
EOF
fi
command -v niri >/dev/null && niri validate -c "$HOME/.config/niri/config.kdl" >/dev/null 2>&1 && echo "==> niri config valid"

# --- 7. status ----------------------------------------------------------------
echo
echo "==> install complete"
echo "    Super+Space in Zen/Chrome  → web modi with current-URL actions"
echo "    browser-meta.py            → standalone URL/og:meta helper (--html for full DOM)"
echo "    favs-add / wytchr-add      → standalone API clients"
echo
echo "    If a browser was running before this install, fully quit and relaunch"
echo "    it so the debug ports come up. Verify:  ss -tln | grep -E '922[23]'"
