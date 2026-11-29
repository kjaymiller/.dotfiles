# Plan: Dolby Atmos speaker tuning on Linux (ThinkPad P14s Gen 6)

Status: **DONE (2026-11-20).** Lenovo's Dolby tuning for subsystem 17AA512B was converted to
EasyEffects presets (Dolby-Balanced/Detailed/Warm). **Dolby-Warm is the chosen preset.**
EasyEffects 8.2.8 (Fedora package) autostarts via niri (`spawn-at-startup` in `niri/.config/niri/config.kdl`).
Presets live in the stow package `easyeffects/.local/share/easyeffects/{output,irs}`.
The default sink is still the real speakers; apps use the tuning by playing to "Easy Effects Sink".
The old `pipewire` stow package was deleted. Radius web search was turned back off.
Regenerate with: `dolby_to_easyeffects.py --windows <extract>/code\$GetExtractPath\$/Dolby/dax3/ext_thinkpad --output-dir ... --irs-dir ... --skip-ee-check --no-reload`
(driver `n3ga127w.exe`, converter in `~/Downloads/lenovo-audio/`). The history below is kept for reference.

## Persistence across reboots (fixed 2026-11-20)

**Symptom:** after a reboot the speakers sounded thin again, even though EasyEffects was running,
Zen was playing into `easyeffects_sink`, and `easyeffects -a output` still reported `Dolby-Warm`.

**Cause:** EasyEffects' **global bypass** was on after restart, so the preset was selected but not
applied. Proof: a test tone measured the same RMS through EasyEffects and straight to the speakers
(13263 vs 13265). With bypass off they differ (10988 vs 9379).

**Fix (all in dotfiles):**
1. `niri/.config/niri/config.kdl`: after `spawn-at-startup "easyeffects" "--hide-window"`:
   ```kdl
   spawn-sh-at-startup "sleep 6; easyeffects -l Dolby-Warm; easyeffects -b 2"
   ```
   This loads Warm and turns bypass off (`-b 2`) on every login.
2. Autoload rule (stowed):
   `easyeffects/.local/share/easyeffects/autoload/output/alsa_output.pci-0000_00_1f.3-platform-skl_hda_dsp_generic.HiFi__Speaker__sink:Speaker.json`
   ```json
   { "device": "<speaker sink name>", "device-description": "Built-in Audio",
     "device-profile": "Speaker", "preset-name": "Dolby-Warm" }
   ```
   EasyEffects 8.x format, taken from `src/presets_autoload_manager.cpp` (v8.2.8). The filename must be
   `<sink node.name>:<route description>.json`, and `device-profile` is the route *description*
   (`Speaker`), not the route name (`[Out] Speaker`). Check with `pw-cli enum-params <device-id> Route`.
   EasyEffects 8 has no GSettings/dconf schema. Its state lives in `~/.config/easyeffects/db/easyeffectsrc`.

**Quick checks:**
```bash
easyeffects -a output        # should print Dolby-Warm
easyeffects -b 2             # force bypass off
easyeffects -l Dolby-Warm    # reload the preset
```
To test, play the same tone to `easyeffects_sink` and to the speaker sink while recording
`<speaker sink>.monitor` with `parecord --raw ... | dd bs=65536 count=1 iflag=fullblock`. If the RMS values
match, the effect is bypassed. (`parecord` + `timeout` into a .wav gave 0 frames here, so use raw capture.)

## Goal

Get the laptop speakers to sound close to Windows' "Dolby Atmos". Use Lenovo's
own Dolby tuning file from the Windows audio driver, converted into an
EasyEffects preset.

What we can realistically get: the speaker tuning EQ curve, bass handling and
volume levelling. Dolby's 3D/surround processing is proprietary and cannot be
reproduced.

## Hardware facts (verified)

| Item | Value |
|---|---|
| Model | Lenovo ThinkPad P14s Gen 6 (Intel), machine type **21QT0024US** |
| Audio controller | Intel Core Ultra 200H/200V HD Audio `[8086:7728]`, subsystem `17aa:512b` |
| Kernel driver | `sof-audio-pci-intel-mtl`, SOF topology `sof-hda-generic-2ch.tplg` |
| Codec | **Realtek ALC257**, vendor `0x10ec0257`, subsystem `0x17aa512b` |
| Speakers | One stereo DAC (node 0x02) → speaker pin 0x14. No separate smart amps (none on I2C/SoundWire). |
| ALSA card | `card 2: sofhdadsp` |
| Speaker sink | `alsa_output.pci-0000_00_1f.3-platform-skl_hda_dsp_generic.HiFi__Speaker__sink` |
| Stack | Fedora, PipeWire 1.6.11 + pipewire-pulse + WirePlumber |
| Disk | Fedora only (no Windows partition), so the tuning file must come from Lenovo's driver download |

Why it sounds tinny: Windows applies Dolby/OEM speaker tuning in software. Linux
plays the speakers raw.

## Current state (as of handoff)

- `~/.dotfiles/pipewire/.config/pipewire/pipewire.conf.d/90-speaker-tune.conf`
  still exists but is **not stowed/active** (`stow -D pipewire` was run).
  `~/.config/pipewire` does not exist. Delete this package once EasyEffects works.
- Default sink is the real speaker sink (above), 76% volume, unmuted.
- `easyeffects` is **not installed**. Installing it needs the user's permission (sudo).
- Radius web search is on, set to **`parallel_zdr_advanced`** ($0.005/search,
  zero data retention, applies to the whole org). Consider switching to
  `parallel_zdr_fast` or `disabled` when done.

## Research leads (found by search, NOT yet read or verified)

Converters (most relevant first):
- https://github.com/antoinecellerier/speaker-tuning-to-easyeffects
  ("Dolby Atmos Speaker Tuning to EasyEffects Presets for Linux")
- https://github.com/wwmm/easyeffects/discussions/4899 (DAX3 XML → EasyEffects converter)
- https://github.com/mister2d/thinkpad-linux-audio (DAX3 tuning for ThinkPads,
  taken from Lenovo's driver. **Check for ready-made P14s Gen 6 / 17AA512B presets first.**)
- https://www.reddit.com/r/Fedora/comments/1tqw2s5/dolby_atmos_on_linux_via_easyeffects

Fallback generic presets: https://github.com/RaduTek/EasyEffects-Presets

Lenovo driver: search did not find the P14s Gen 6 page. Start from
https://pcsupport.lenovo.com, search for "21QT", then Drivers & Software → Audio →
"Realtek Audio Driver". Ask the user to download it if scraping fails.

## Steps

1. **Read the leads.** Fetch the READMEs above. Check whether mister2d's repo already
   has presets for subsystem `17AA512B` / P14s Gen 6. If it does, skip to step 4.
   Note each converter's input format (DAX3 XML) and dependencies.
2. **Get the driver.** Download Lenovo's Realtek audio driver `.exe` for 21QT into
   `~/Downloads/lenovo-audio/`. Unpack it with `7z x` (install `p7zip` if missing;
   ask first) or `innoextract`.
3. **Find the tuning XML.** Search for DAX3 files, e.g.
   `grep -ril "17AA512B\|512B" --include='*.xml'`, or look for files named like
   `DEV_0257_SUBSYS_17AA512B*.xml`. Several tunings can exist; pick the one matching
   subsystem `17AA512B`. Run the converter and get the EasyEffects preset JSON
   (plus any impulse response file it makes).
4. **Install EasyEffects** (ask first): `sudo dnf install easyeffects`, or the
   Flatpak `com.github.wwmm.easyeffects`. Note: the Flatpak keeps its presets under
   `~/.var/app/...`, not `~/.config/easyeffects`.
5. **Add to dotfiles.** Create a stow package
   `~/.dotfiles/easyeffects/.config/easyeffects/output/<preset>.json` (plus `irs/`
   if needed), then `cd ~/.dotfiles && stow easyeffects`. Do **not** put README/PLAN
   files inside stow package dirs, because they would get linked into `~`.
6. **Load and test** (rules below). Then let the user listen and compare.
7. **Clean up:** remove the old `~/.dotfiles/pipewire` package, update
   `~/.dotfiles/README.md` (stow list) and suggest turning Radius web search back down.

## Safety rules (learned the hard way, so follow these)

Earlier in this session a hand-written PipeWire filter-chain caused **total audio loss**:
- A bad port name (`bassmix:In` instead of `In 1`/`In 2`) stopped PipeWire from
  starting, and pipewire-pulse went down with it.
- After that was fixed, the filter's output stream into the speaker sink stayed
  `Corked: yes`, so it accepted audio but played nothing. It was the default sink,
  so everything went silent.
- It was wrongly reported as "verified". `speaker-test -D <pulse sink>` fails
  (`Playback open error: -2`) because it is ALSA-only, and the error was hidden by `>/dev/null`.

Rules:
- **Never make an effect sink the default without the user's OK** and a passing
  real-signal test.
- **Never hand-edit `~/.config/pipewire` again.** Use EasyEffects.
- Before restarting PipeWire, test the config: `timeout 5 pipewire 2>&1 | head`
  shows parse errors (`unknown input port`, etc.).
- After any restart, wait about 3 seconds and check **all** services:
  `systemctl --user is-active pipewire pipewire-pulse wireplumber`.
- **Check for real sound**, not just that links exist:
  ```bash
  SINK=alsa_output.pci-0000_00_1f.3-platform-skl_hda_dsp_generic.HiFi__Speaker__sink
  pw-play /tmp/tone.wav &      # tone: 2s 440Hz 16-bit stereo 48k (regenerate with python wave if missing)
  sleep 0.5
  timeout -s INT 1.5 parecord -d $SINK.monitor /tmp/out.wav   # SIGINT so the WAV header gets written
  wait
  python3 - <<'EOF'
  import wave,struct,math
  w=wave.open('/tmp/out.wav'); n=w.getnframes(); s=struct.unpack('<%dh'%(n*w.getnchannels()),w.readframes(n))
  print('RMS', math.sqrt(sum(x*x for x in s)/len(s)))   # expect well above 0
  EOF
  ```
  Also check `pactl list sink-inputs`: streams must show `Corked: no`.
- Don't run `pkill -f pw-play` inside a bash tool call. It matches and kills the tool's
  own shell (exit 143). Use `pgrep -x pw-play | xargs -r kill`.
- Never hide stderr from test commands.
- Ask before any `sudo`/package install.

## Rollback (give this to the user)

- Turn off EasyEffects' global bypass/power toggle, or quit EasyEffects.
- Full revert: `cd ~/.dotfiles && stow -D easyeffects`, then
  `systemctl --user restart pipewire pipewire-pulse wireplumber`, then
  `pactl set-default-sink alsa_output.pci-0000_00_1f.3-platform-skl_hda_dsp_generic.HiFi__Speaker__sink`.
- Remind the user to restart apps that were playing (browsers stay tied to old sinks).
