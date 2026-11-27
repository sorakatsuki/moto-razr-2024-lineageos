#!/usr/bin/env bash
# check-build-host.sh — check whether this Linux host can compile LineageOS 23.2 / AOSP.

set -uo pipefail

ARCH="$(uname -m)"
MEM_GB="$(awk '/MemTotal/ {printf "%d", $2/1024/1024}' /proc/meminfo)"
SWAP_GB="$(awk '/SwapTotal/ {printf "%d", $2/1024/1024}' /proc/meminfo)"
AVAIL_GB="$(df -BG . | awk 'NR==2 {gsub("G","",$4); print $4}')"

echo "=== LineageOS Build Host Preflight Check ==="
echo "  Host kernel : $(uname -sr)"
echo "  CPU arch    : $ARCH"
echo "  RAM / Swap  : ${MEM_GB} GB RAM + ${SWAP_GB} GB swap"
echo "  Free disk   : ${AVAIL_GB} GB (on $(df -h . | awk 'NR==2 {print $1}'))"
echo

BLOCKERS=0

if [ "$ARCH" != "x86_64" ]; then
  echo "[BLOCKER] Architecture is '$ARCH', NOT 'x86_64'."
  echo "          AOSP/LineageOS prebuilts (soong, clang, build-tools) only ship linux-x86_64 binaries."
  echo "          Use this machine for authoring, ADB contract capture, firmware unpacking, and fastboot"
  echo "          flashing, and run the actual LineageOS compilation on an x86_64 Linux machine or cloud VM."
  BLOCKERS=$((BLOCKERS + 1))
else
  echo "[OK]      Architecture is x86_64."
fi

if [ "$((MEM_GB + SWAP_GB))" -lt 32 ]; then
  echo "[WARN]    Total memory (RAM + swap = $((MEM_GB + SWAP_GB)) GB) is below 32 GB."
  echo "          Soong/Metalava/lld may OOM unless swap is expanded to >= 32 GB total."
else
  echo "[OK]      Total memory >= 32 GB."
fi

if [ "$AVAIL_GB" -lt 350 ]; then
  echo "[WARN]    Free disk (${AVAIL_GB} GB) is below the ~350-450 GB needed for a full LineageOS checkout + out/."
else
  echo "[OK]      Free disk >= 350 GB."
fi

echo
echo "=== Tool Check ==="
for t in git git-lfs repo python3 adb fastboot simg2img lpunpack fsck.erofs patchelf java xmllint; do
  if command -v "$t" >/dev/null 2>&1; then
    printf "  [OK]      %-14s %s\n" "$t" "$(command -v "$t")"
  else
    printf "  [MISSING] %-14s\n" "$t"
  fi
done

echo
if [ "$BLOCKERS" -gt 0 ]; then
  echo "Result: Host has $BLOCKERS hard build blocker(s) (see above)."
  exit 1
else
  echo "Result: Host architecture OK for LineageOS compilation."
fi
