#!/usr/bin/env bash
set -euo pipefail

readonly WAIT_TIMEOUT_SECONDS=${WAYLAND_STARTUP_WAIT:-45}
readonly WAIT_INTERVAL_SECONDS=0.2

log() {
  printf 'wayland-startup-order: %s\n' "$*" >&2
}

list_windows() {
  if [[ -n ${MANGO_INSTANCE_SIGNATURE:-} ]]; then
    mmsg get all-clients
  else
    niri msg --json windows
  fi
}

matching_window_count() {
  local app_pattern="$1"
  local title_pattern="$2"
  local windows_json

  windows_json=$(list_windows) || return 1

  python3 -c '
import json
import re
import sys

app_pattern, title_pattern = sys.argv[1:3]
app_re = re.compile(app_pattern) if app_pattern else None
title_re = re.compile(title_pattern) if title_pattern else None
windows = json.load(sys.stdin)
if isinstance(windows, dict):
    windows = windows["clients"]

count = 0
for window in windows:
    app_id = str(window.get("app_id") or window.get("appid") or "")
    title = str(window.get("title") or "")
    if (app_re and app_re.search(app_id)) or (title_re and title_re.search(title)):
        count += 1

print(count)
' "$app_pattern" "$title_pattern" <<<"$windows_json"
}

wait_for_new_window() {
  local description="$1"
  local app_pattern="$2"
  local title_pattern="$3"
  local previous_count="$4"
  local deadline=$((SECONDS + WAIT_TIMEOUT_SECONDS))
  local current_count

  while (( SECONDS < deadline )); do
    if current_count=$(matching_window_count "$app_pattern" "$title_pattern"); then
      if [[ -z $previous_count ]]; then
        # The first successful observation establishes a baseline, not a new window.
        previous_count=$current_count
      elif (( current_count > previous_count )); then
        return 0
      fi
    fi

    sleep "$WAIT_INTERVAL_SECONDS"
  done

  log "timed out waiting for ${description}; continuing startup"
  return 1
}

spawn_and_wait() {
  local description="$1"
  local app_pattern="$2"
  local title_pattern="$3"
  local previous_count

  shift 3

  previous_count=$(matching_window_count "$app_pattern" "$title_pattern") || previous_count=''
  if [[ -n ${MANGO_INSTANCE_SIGNATURE:-} ]]; then
    mmsg dispatch "spawn,$*"
  else
    "$@" &
  fi
  wait_for_new_window "$description" "$app_pattern" "$title_pattern" "$previous_count" || true
}

pgrep -x waybar >/dev/null || waybar &
# ~/.local/bin/ardia is the CLI, not the browser.
if [[ -x $HOME/.nix-profile/bin/ardia ]]; then
  spawn_and_wait "Ardia" '(?i)(^|\.)ardia$' '(?i)\bardia\b' "$HOME/.nix-profile/bin/ardia"
else
  spawn_and_wait "Zen Browser" '(?i)(^zen$|app\.zen_browser\.zen)' '(?i)zen browser' zen
fi
if [[ -n ${MANGO_INSTANCE_SIGNATURE:-} ]]; then
  spawn_and_wait "Herdr" '^herdr-app$' '(?i)herdr' herdr-app
  beeper_command=(beeper)
else
  spawn_and_wait "WezTerm" '^org\.wezfurlong\.wezterm$' '(?i)wezterm' wezterm
  # Beeper can paste from the clipboard on Niri when running through XWayland.
  beeper_command=(env -u NIXOS_OZONE_WL beeper --ozone-platform=x11)
fi
spawn_and_wait "Beeper" '(?i)(beepertexts|beeper|com\.automattic\.beeper)' '(?i)beeper' "${beeper_command[@]}"

if [[ -z ${MANGO_INSTANCE_SIGNATURE:-} && -n ${NIRI_SOCKET:-} ]]; then
  nirius &
fi
fcitx5 -d --replace &

if ! pgrep -u "$(id -u)" -x speakoflow >/dev/null; then
  python3 "$(dirname "${BASH_SOURCE[0]}")/speakoflow-cleanup.py"
fi
speakoflow --start-hidden &

# Keep shell-launched Nix FHS apps alive: their wrappers use --die-with-parent.
wait
