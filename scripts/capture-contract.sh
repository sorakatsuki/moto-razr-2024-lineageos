#!/usr/bin/env bash
# capture-contract.sh — record the aito hardware contract from stock Android.
#
# Motorola Razr 2024 / Razr 50 (aito, MediaTek MT6878 / Dimensity 7300X, XT2453).
# Adapted from drabikp/arcfox-port/scripts/capture-contract.sh (Apache-2.0).
#
# The phone must be booted into STOCK ANDROID with USB debugging enabled.
# Everything here is read-only. Nothing is flashed or modified.
#
# Run once per hinge posture so the captures can be diffed:
#   ./scripts/capture-contract.sh closed   # lid shut, outer cover screen active
#   ./scripts/capture-contract.sh half     # ~110 deg laptop mode -> HALF_OPENED_MAIN
#   ./scripts/capture-contract.sh open     # fully flat 180 deg -> OPENED
#   ./scripts/capture-contract.sh tent     # ~70 deg crease UP -> TENT
#
# Then lock the exact inner display ID into the device tree:
#   python3 scripts/patch-display-ids.py contract/open/dumpsys-display.txt

set -uo pipefail

STATE="${1:-}"
case "$STATE" in
  closed|half|open|tent) ;;
  *)
    echo "usage: $0 {closed|half|open|tent}" >&2
    exit 2
    ;;
esac

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/contract/$STATE"
COMMON="$ROOT/contract/common"
mkdir -p "$OUT" "$COMMON"

if ! command -v adb >/dev/null 2>&1; then
  echo "adb not found. Install android-tools / platform-tools." >&2
  exit 1
fi

if [ -z "$(adb devices | awk 'NR>1 && $2=="device"')" ]; then
  echo "No authorized ADB device found. Enable USB debugging and authorize this host." >&2
  adb devices -l >&2
  exit 1
fi

say() { printf '  %-34s' "$1"; }
ok()  { echo "ok"; }

grab() {
  local dest="$1"; shift
  say "$(basename "$dest")"
  adb shell "$@" >"$dest" 2>&1 || true
  ok
}

echo "=== aito (Razr 2024 / XT2453) hardware contract: state=$STATE ==="
echo
echo "State-dependent captures -> contract/$STATE/"

grab "$OUT/dumpsys-display.txt"         dumpsys display
grab "$OUT/surfaceflinger-displays.txt" dumpsys SurfaceFlinger --display-id
grab "$OUT/device-state.txt"            "dumpsys device_state || cmd device_state print-states || echo UNAVAILABLE"
grab "$OUT/sensorservice.txt"           dumpsys sensorservice
grab "$OUT/display-power.txt"           "dumpsys power | head -n 80"

echo
echo "Static captures -> contract/common/"

grab "$COMMON/getprop.txt"              "getprop | sort"
grab "$COMMON/uname.txt"                uname -a
grab "$COMMON/cpuinfo.txt"              "cat /proc/cpuinfo"
grab "$COMMON/platform.txt"             "getprop ro.board.platform; getprop ro.hardware; getprop ro.product.device; getprop ro.build.fingerprint; getprop ro.vendor.build.security_patch"
grab "$COMMON/lshal.txt"                lshal
grab "$COMMON/services.txt"             service list
grab "$COMMON/media-camera.txt"         dumpsys media.camera
grab "$COMMON/camera-ids.txt"           "cmd media.camera get-camera-ids || echo UNAVAILABLE"
grab "$COMMON/getevent.txt"             getevent -il
grab "$COMMON/partitions.txt"           "ls -l /dev/block/by-name/ 2>&1"

echo
echo "Done (state=$STATE)."
echo "Next steps:"
echo "  1. Capture remaining postures (closed / half / open / tent)."
echo "  2. Run: python3 scripts/patch-display-ids.py contract/open/dumpsys-display.txt"
echo "  3. In bootloader fastboot mode, verify super partition byte size:"
echo "       fastboot getvar partition-size:super"
echo "  NOTE: Do NOT commit contract/common/getprop.txt publicly — it contains serial/IMEI props."
