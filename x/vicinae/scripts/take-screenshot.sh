#!/usr/bin/env bash
# @vicinae.schemaVersion 1
# @vicinae.title Take Screenshot
# @vicinae.mode silent
# @vicinae.keywords ["screenshot", "capture", "region", "clipboard"]
# @vicinae.description Select a screen region, save it as PNG, and copy it to the clipboard.
# @vicinae.exec ["bash"]

set -e

# Let Vicinae finish immediately so its 10-second script timeout doesn't limit selection.
(
    trap 'notify-send "Screenshot failed"' ERR
    sleep 0.2
    if vicinae state open; then
        vicinae close
    fi
    region=$(slurp -w 0) || exit 0

    directory=$HOME/Pictures/Screenshots
    mkdir -p -- "$directory"
    screenshot=$(mktemp -- "$directory/$(date +%F_%H-%M-%S)-XXXXXX.png")
    trap 'rm -f -- "$screenshot"' EXIT
    grim -g "$region" "$screenshot"
    trap - EXIT
    wl-copy --type image/png < "$screenshot"
    notify-send "Screenshot copied" "$screenshot"
) </dev/null >/dev/null 2>&1 &
