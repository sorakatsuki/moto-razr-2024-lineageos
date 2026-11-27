#!/usr/bin/env bash
# extract-firmware.sh — unpack a Motorola RSA stock firmware package for aito (XT2453)
# into mountable partition images, an extracted filesystem tree, and prebuilt boot images.
#
# Adapted from drabikp/arcfox-port/scripts/extract-firmware.sh (Apache-2.0) for MT6878.
#
# Usage:
#   ./scripts/extract-firmware.sh <rsa-romfiles-dir> [output-dir]
#
# Example (under WSL2 pointing at Motorola RSA download cache on C:\):
#   ./scripts/extract-firmware.sh \
#     "/mnt/c/ProgramData/RSA/Download/RomFiles/AITO_G_..." \
#     ~/android/firmware/aito
#
# Required tools: simg2img, lpunpack, fsck.erofs (Ubuntu: android-sdk-libsparse-utils, lpunpack, erofs-utils)

set -uo pipefail

SRC="${1:-}"
OUT="${2:-$HOME/android/firmware/aito}"

if [ -z "$SRC" ] || [ ! -d "$SRC" ]; then
  echo "usage: $0 <rsa-romfiles-dir> [output-dir]" >&2
  exit 2
fi

MISSING=0
for t in simg2img lpunpack fsck.erofs; do
  if ! command -v "$t" >/dev/null 2>&1; then
    echo "MISSING tool: $t" >&2
    MISSING=1
  fi
done
if [ "$MISSING" -ne 0 ]; then
  echo "Install required tools on Ubuntu/Debian:" >&2
  echo "  sudo apt install -y android-sdk-libsparse-utils erofs-utils p7zip-full" >&2
  echo "  (lpunpack comes from AOSP out/host/linux-x86/bin/lpunpack or python/apt android-tools)" >&2
  exit 1
fi

mkdir -p "$OUT"/{images,extracted,boot-prebuilts}

echo "==> Source RSA directory: $SRC"
if compgen -G "$SRC/*.info.txt" >/dev/null; then
  grep -E "Build Fingerprint|Android Version|Build Id|Modem Version" "$SRC"/*.info.txt | sed 's/^/    /'
  cp "$SRC"/*.info.txt "$OUT/build-info.txt" 2>/dev/null || true
fi

# --- 1. Merge super.img_sparsechunk.0..N-1 in strict numeric order ----------
# CRITICAL: Never use shell glob `super.img_sparsechunk.*` (sorts .10 before .2
# and silently corrupts super.img).
if [ ! -f "$OUT/images/super.img" ]; then
  echo "==> Merging super.img sparse chunks (numeric order)"
  mapfile -t CHUNKS < <(find "$SRC" -maxdepth 1 -name 'super.img_sparsechunk.*' \
                        | awk -F'sparsechunk\\.' '{printf "%d\t%s\n", $2, $0}' \
                        | sort -n | cut -f2-)
  if [ "${#CHUNKS[@]}" -eq 0 ]; then
    echo "ERROR: No super.img_sparsechunk.* files found in $SRC" >&2
    exit 1
  fi

  EXPECT=0
  for c in "${CHUNKS[@]}"; do
    idx="${c##*sparsechunk.}"
    if [ "$idx" != "$EXPECT" ]; then
      echo "ERROR: Chunk sequence gap/mismatch: expected $EXPECT, got $idx" >&2
      exit 1
    fi
    EXPECT=$((EXPECT + 1))
  done
  echo "    Verified ${#CHUNKS[@]} contiguous chunks: 0..$((EXPECT - 1))"
  simg2img "${CHUNKS[@]}" "$OUT/images/super.img" || exit 1
  echo "    super.img size: $(du -h "$OUT/images/super.img" | cut -f1)"
else
  echo "==> super.img already exists, skipping merge"
fi

# --- 2. Unpack dynamic logical partitions from super.img --------------------
echo "==> Unpacking super.img with lpunpack"
lpunpack "$OUT/images/super.img" "$OUT/images/" || exit 1

# --- 3. Extract all aito MT6878 dynamic partitions --------------------------
echo "==> Extracting EROFS/EXT4 partitions"
for p in vendor product system system_ext vendor_dlkm system_dlkm odm; do
  for cand in "$OUT/images/${p}_a.img" "$OUT/images/${p}.img"; do
    [ -f "$cand" ] || continue
    dest="$OUT/extracted/$p"
    if [ -d "$dest" ] && [ -n "$(ls -A "$dest" 2>/dev/null)" ]; then
      echo "    $p already extracted, skipping"
      break
    fi
    printf '    %-14s ' "$p"
    mkdir -p "$dest"
    if fsck.erofs --extract="$dest" --overwrite "$cand" >/dev/null 2>&1; then
      echo "ok (erofs, $(find "$dest" -type f | wc -l) files)"
    elif command -v 7z >/dev/null 2>&1 && 7z x -y -o"$dest" "$cand" >/dev/null 2>&1; then
      echo "ok (7z/ext4, $(find "$dest" -type f | wc -l) files)"
    else
      echo "FAILED (inspect manually with file $cand)"
    fi
    break
  done
done

# --- 4. Stage boot / vendor_boot / dtbo / init_boot for prebuilt bring-up ---
echo "==> Staging boot images for prebuilt kernel bring-up"
for img in boot.img vendor_boot.img dtbo.img init_boot.img vbmeta.img; do
  if [ -f "$SRC/$img" ]; then
    cp "$SRC/$img" "$OUT/boot-prebuilts/$img"
    echo "    copied $img"
  fi
done

if command -v unpack_bootimg >/dev/null 2>&1 && [ -f "$OUT/boot-prebuilts/boot.img" ]; then
  unpack_bootimg --boot_img "$OUT/boot-prebuilts/boot.img" --out "$OUT/boot-prebuilts/unpacked-boot" >/dev/null 2>&1 || true
  [ -f "$OUT/boot-prebuilts/vendor_boot.img" ] && \
    unpack_bootimg --boot_img "$OUT/boot-prebuilts/vendor_boot.img" --out "$OUT/boot-prebuilts/unpacked-vendor-boot" >/dev/null 2>&1 || true
  echo "    Unpacked boot.img / vendor_boot.img into $OUT/boot-prebuilts/"
  echo "    Copy kernel, dtb, and dtbo.img into device/motorola/aito/prebuilts/ for TARGET_FORCE_PREBUILT_KERNEL=true."
fi

echo
echo "=== Extraction complete ==="
echo "Blob root: $OUT/extracted"
echo "Run next (inside your synced LineageOS tree):"
echo "  cd device/motorola/aito && ./extract-files.sh $OUT/extracted"
