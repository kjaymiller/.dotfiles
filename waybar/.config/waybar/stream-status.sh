#!/usr/bin/env bash
# Waybar indicator for ~/.local/bin/stream. Reads the session file `stream`
# writes, so it never touches butt except to ask whether the broadcast is up.
#   off                         → dim "○ off"
#   recording                   → blinking red "● REC mm:ss"  (+ " LIVE" when on air)
#   a track recorder died       → amber "● REC ⚠ mm:ss"      (tooltip names it)
#   broadcast only (no rec)     → amber "● LIVE"
# Tooltip lists each track and its size — sizes growing = audio is flowing.
# Refreshed instantly by `pkill -RTMIN+8 waybar`; polls every 2s as fallback.

emit() { jq -cn --arg text "$1" --arg class "$2" --arg tooltip "$3" \
    '{text: $text, class: $class, tooltip: $tooltip}'; }

rt="${XDG_RUNTIME_DIR:-/tmp}/stream"
sf="$rt/session"
format="flac"; [[ -f "$HOME/.config/stream/stream.conf" ]] && source "$HOME/.config/stream/stream.conf"

butt_up=0; pgrep -fx butt >/dev/null 2>&1 && butt_up=1
live=""
if (( butt_up )); then
    c=$(stream-butt-status 2>/dev/null | awk -F': ' '$1 == "connected" {print $2; exit}')
    [[ "$c" == 1 ]] && live=" LIVE"
fi

if [[ ! -f "$sf" ]]; then
    if (( butt_up )); then
        emit "● LIVE" "stream-live" "Broadcast only — not recording\nClick to stop"
    else
        emit "○ off" "stream-off" "Stream stopped\nClick to start"
    fi
    exit 0
fi

dir=$(awk -F= '$1 == "dir" {sub(/^[^=]*=/, ""); print}' "$sf")
start=$(awk -F= '$1 == "start" {print $2}' "$sf")
secs=$(( $(date +%s) - ${start:-$(date +%s)} ))
t=$(printf '%02d:%02d' $((secs / 60)) $((secs % 60)))
(( secs >= 3600 )) && t=$(printf '%d:%02d:%02d' $((secs / 3600)) $((secs % 3600 / 60)) $((secs % 60)))

tip="${dir/#$HOME/~}"
dead=""
while IFS== read -r key pid; do
    [[ "$key" == pid_* ]] || continue
    track=${key#pid_}
    size=$(du -h "$dir/$track.$format" 2>/dev/null | cut -f1)
    if kill -0 "$pid" 2>/dev/null; then tip+="\n● $track  ${size:-0}"
    else tip+="\n✗ $track  DEAD"; dead=1; fi
done < "$sf"

if [[ -n "$dead" ]]; then
    emit "● REC ⚠ $t" "stream-live" "A track recorder stopped!\n$tip\nClick to stop"
else
    emit "● REC${live} $t" "stream-rec" "$tip\nClick to stop"
fi
