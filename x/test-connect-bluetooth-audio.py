#!/usr/bin/env python3
"""Run with python3 x/test-connect-bluetooth-audio.py (no headset required)."""
import os
from pathlib import Path
import subprocess
import tempfile

script = Path(__file__).resolve().with_name("connect-bluetooth-audio.sh")
with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)
    stub = root / "command"
    stub.write_text(r'''#!/usr/bin/env bash
address=AA:BB:CC:DD:EE:FF
uuid=0000110b-0000-1000-8000-00805f9b34fb
device=/org/bluez/hci1/dev_${address//:/_}
case "${0##*/} $*" in
  "bluetoothctl devices Paired") echo "Device $address Test Headset" ;;
  "bluetoothctl info $address") printf 'Connected: yes\nUUID: Audio Sink (%s)\n' "$uuid" ;;
  "busctl "*" tree org.bluez") echo "$device" ;;
  "busctl "*" org.bluez $device org.bluez.Device1 Disconnect") ;;
  "busctl "*" org.bluez $device org.bluez.Device1 Connect")
    touch full-connect-attempted
    echo 'Call failed: Operation already in progress' >&2
    exit 1 ;;
  "busctl "*" org.bluez $device org.bluez.Device1 ConnectProfile s $uuid")
    [[ -f full-connect-attempted ]] || exit 1
    touch stereo-ready ;;
  "pactl list cards")
    if [[ -f stereo-ready ]]; then
      printf 'Card #12\nName: bluez_card.AA_BB_CC_DD_EE_FF\na2dp-sink: Stereo (sinks: 1, sources: 0, priority: 1, available: yes)\nActive Profile: a2dp-sink\n'
    fi ;;
  "pactl list short sinks") echo '42 bluez_output.AA_BB_CC_DD_EE_FF.1 PipeWire s16le 2ch 48000Hz SUSPENDED' ;;
  "pactl list short sink-inputs") echo '73 61 75 PipeWire s16le 2ch 48000Hz' ;;
  "pactl set-default-sink "*|"pactl set-sink-mute "*|"pactl move-sink-input "*) printf '%s\n' "$*" >> routing ;;
  "sleep 0.25") ;;
  *) printf 'Unexpected command: %s %s\n' "$0" "$*" >&2; exit 2 ;;
esac
''')
    stub.chmod(0o755)
    for command in ("bluetoothctl", "busctl", "pactl", "sleep"):
        (root / command).symlink_to(stub)

    result = subprocess.run(
        ["bash", str(script)], cwd=root, capture_output=True, text=True, timeout=5,
        env={**os.environ, "PATH": f"{root}{os.pathsep}{os.environ['PATH']}"},
    )
    assert result.returncode == 0, result.stdout + result.stderr
    sink = "bluez_output.AA_BB_CC_DD_EE_FF.1"
    assert set((root / "routing").read_text().splitlines()) == {
        f"set-default-sink {sink}", f"set-sink-mute {sink} 0", f"move-sink-input 73 {sink}",
    }
print("Bluetooth audio fallback: recovered stereo and routed playback after BlueZ Connect failed")
