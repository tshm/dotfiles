#!/usr/bin/env bash
# Run with bash x/test-wayland-startup-order.sh. No compositor or desktop apps needed.
set -euo pipefail
script=$(realpath "$(dirname "$0")/wayland-startup-order.sh")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

run_session() (
  export HOME="$tmp" WAYLAND_STARTUP_WAIT=4
  unset NIRI_SOCKET MANGO_INSTANCE_SIGNATURE
  local terminal=wezterm app=org.wezfurlong.wezterm
  if [[ $1 == mango ]]; then
    export MANGO_INSTANCE_SIGNATURE=test
    terminal=herdr-app app=herdr-app
  fi

  # Queries run in subshells. A shared descriptor advances across observations.
  # Zen: unknown → one → failure → still one → two. Terminal: zero → one.
  # Beeper: unknown → one existing window, never a second one.
  exec 3<<< $'error\nzen\nerror\nzen\nzen zen\nempty\n'"$app"$'\nerror'
  windows() {
    local observation id clients='' key=app_id
    read -r observation <&3 || observation=beeper
    [[ $observation != error ]] || return 1
    [[ $observation != empty ]] || observation=''
    if [[ -n ${MANGO_INSTANCE_SIGNATURE:-} ]]; then key=appid; fi
    for id in $observation; do
      clients+="${clients:+,}{\"$key\":\"$id\"}"
    done
    if [[ $key == appid ]]; then printf '{"clients":[%s]}\n' "$clients"; else printf '[%s]\n' "$clients"; fi
  }
  launch() { printf '%s %s\n' "$SECONDS" "$1"; }
  mmsg() {
    if [[ $1 == get ]]; then windows; else launch "${2#spawn,}"; fi
  }
  niri() { windows; }
  zen() { launch zen; }
  wezterm() { launch wezterm; }
  env() { [[ $* == '-u NIXOS_OZONE_WL beeper --ozone-platform=x11' ]] && launch beeper; }
  pgrep() { return 0; }
  fcitx5() { :; }
  speakoflow() { :; }
  # Remove Bash's wall-clock behavior so each simulated sleep advances one tick.
  unset SECONDS
  SECONDS=0
  sleep() { (( ++SECONDS )); }
  # shellcheck disable=SC1090
  source "$script" >"$tmp/launches" 2>"$tmp/warnings"
  # Niri launches asynchronously; compare the launch ticks, not stdout scheduling.
  diff -u <(printf '0 zen\n3 %s\n3 beeper\n' "$terminal" | sort) <(sort "$tmp/launches")
  diff -u <(echo 'wayland-startup-order: timed out waiting for Beeper; continuing startup') "$tmp/warnings"
  printf '%s: launch order and readiness passed\n' "$1"
)

run_session mango
run_session niri
