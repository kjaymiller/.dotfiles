#!/usr/bin/env bash
# Ethernet takes priority when any wired NIC has a carrier; wifi is the fallback.
# Emits waybar JSON: {"text", "tooltip", "class"}
# The widget id is "network" so existing #network CSS rules keep working.
set -euo pipefail

STATE="/tmp/.waybar-net-$UID"

# --- link selection ---------------------------------------------------------
eth=""
for dev in /sys/class/net/e*/; do          # enp*, eth*, ...
  if [[ $(cat "${dev}carrier" 2>/dev/null || true) == 1 ]]; then
    eth=$(basename "$dev")
    break
  fi
done

wifi=""
for dev in /sys/class/net/wl*/; do
  if [[ $(cat "${dev}operstate" 2>/dev/null || true) == up ]]; then
    wifi=$(basename "$dev")
    break
  fi
done

# --- bandwidth from /proc/net/dev deltas ------------------------------------
sample() { # dev -> "$rx $tx now"
  awk -v d="$1:" '$1 == d {print $2, $10, systime()}' /proc/net/dev
}
fmt() { # human-readable bytes/s, like waybar's {bandwidthDownBytes}
  numfmt --to=iec --suffix=B "$1" 2>/dev/null || echo "${1}B"
}
rate() { # dev -> "⏓ X ⏑ Y" per second
  local rx tx now prx ptx ptime
  read -r rx tx now < <(sample "$1")
  if [[ -r $STATE ]]; then
    read -r prx ptx ptime < "$STATE"
  else
    prx=$rx ptx=$tx ptime=$((now - 1))
  fi
  printf '%s %s %s\n' "$rx" "$tx" "$now" > "$STATE"
  local dt=$((now - ptime))
  if ((dt < 1)); then dt=1; fi
  local down=$((rx - prx)) up=$((tx - ptx))
  if ((down < 0)); then down=0; fi   # counter reset / namespace change
  if ((up < 0)); then up=0; fi
  echo "⏓ $(fmt $((down / dt)))/s ⏑ $(fmt $((up / dt)))/s"
}

# --- output -----------------------------------------------------------------
if [[ -n $eth ]]; then
  speed=$(cat "/sys/class/net/$eth/speed" 2>/dev/null || echo '?')
  printf '{"text": "󰈀 ", "class": "ethernet", "tooltip": "%s (%sMb/s) %s"}\n' \
    "$eth" "$speed" "$(rate "$eth")"
elif [[ -n $wifi ]]; then
  line=$(iw dev "$wifi" link 2>/dev/null || true)
  essid=$(awk -F': *' '/^SSID:/ {print $2; exit}' <<< "$line")
  dbm=$(awk '/signal:/ {print int($2); exit}' <<< "$line")
  pct=0
  if [[ -n ${dbm:-} ]]; then
    pct=$(( (dbm + 100) * 2 ))
    ((pct > 100)) && pct=100
    ((pct < 0)) && pct=0
  fi
  # waybar-style signal icons: none, weak -> strong
  icon=󰤯
  if ((pct >= 80)); then icon=󰤨
  elif ((pct >= 60)); then icon=󰤥
  elif ((pct >= 40)); then icon=󰤢
  elif ((pct >= 20)); then icon=󰤟
  fi
  printf '{"text": "%s  %s", "class": "wifi", "tooltip": "%s (%s%%) %s"}\n' \
    "$icon" "${essid:-?}" "${essid:-?}" "$pct" "$(rate "$wifi")"
else
  printf '{"text": "󰤭 ", "class": "disconnected", "tooltip": "No network"}\n'
fi
