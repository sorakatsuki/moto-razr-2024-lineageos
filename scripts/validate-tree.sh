#!/usr/bin/env bash
# validate-tree.sh — static validation of the aito bring-up tree (XML, shell, rootdir, manifest, placeholders).

set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEV="$ROOT/device/motorola/aito"
ERRORS=0
WARNINGS=0

echo "=== Validating Moto Razr 2024 (aito) bring-up workspace ==="
echo "Root: $ROOT"
echo

# 1. XML well-formedness check across manifest & device tree
echo "1) Checking XML files..."
python3 - "$ROOT" <<'PY'
import pathlib, sys, xml.etree.ElementTree as ET
root = pathlib.Path(sys.argv[1])
xml_files = sorted(root.rglob("*.xml"))
bad = 0
for f in xml_files:
    try:
        ET.parse(f)
    except Exception as e:
        print(f"  [ERROR] Invalid XML: {f.relative_to(root)} -> {e}")
        bad += 1
print(f"  Parsed {len(xml_files)} XML files ({bad} errors)")
sys.exit(1 if bad else 0)
PY
[ $? -ne 0 ] && ERRORS=$((ERRORS + 1))

# 2. Shell script syntax check
echo "2) Checking bash script syntax..."
SH_BAD=0
while IFS= read -r -d '' f; do
  if ! bash -n "$f" 2>/dev/null; then
    echo "  [ERROR] Bash syntax error in ${f#$ROOT/}"
    bash -n "$f"
    SH_BAD=$((SH_BAD + 1))
  fi
done < <(find "$ROOT/scripts" "$DEV" -maxdepth 2 -name '*.sh' -print0)
echo "  Shell syntax check complete ($SH_BAD errors)"
[ "$SH_BAD" -ne 0 ] && ERRORS=$((ERRORS + 1))

# 3. Verify rootdir/Android.bp referenced source files exist
echo "3) Checking rootdir/Android.bp src files..."
python3 - "$DEV/rootdir" <<'PY'
import pathlib, re, sys
rd = pathlib.Path(sys.argv[1])
bp = (rd / "Android.bp").read_text(encoding="utf-8")
srcs = re.findall(r'src:\s*"([^"]+)"', bp)
missing = [s for s in srcs if not (rd / s).is_file()]
for m in missing:
    print(f"  [ERROR] Missing rootdir file referenced in Android.bp: {m}")
print(f"  Verified {len(srcs)} rootdir Android.bp modules ({len(missing)} missing)")
sys.exit(1 if missing else 0)
PY
[ $? -ne 0 ] && ERRORS=$((ERRORS + 1))

# 4. Verify all PRODUCT_COPY_FILES local sources in device.mk exist (ignoring AOSP framework paths)
echo "4) Checking local paths in BoardConfig.mk and device.mk..."
python3 - "$DEV" <<'PY'
import pathlib, re, sys
dev = pathlib.Path(sys.argv[1])
missing = []
checked = 0
for mk in ("BoardConfig.mk", "device.mk"):
    text = (dev / mk).read_text(encoding="utf-8")
    for m in re.finditer(r'\$\((?:LOCAL_PATH|DEVICE_PATH)\)/([^\s:\\\)]+)', text):
        rel = m.group(1)
        if any(ch in rel for ch in ("*", "$", "[")):
            continue
        if rel.startswith("prebuilts/") or rel == "fold/display_id_inner.xml":
            continue
        checked += 1
        if not (dev / rel).exists():
            missing.append(f"{mk}: {rel}")
for m in missing:
    print(f"  [ERROR] Missing local path: {m}")
print(f"  Checked {checked} local file/dir references ({len(missing)} missing)")
sys.exit(1 if missing else 0)
PY
[ $? -ne 0 ] && ERRORS=$((ERRORS + 1))

# 5. Pre-flash readiness warnings (placeholders & extracted binaries)
echo "5) Pre-flash readiness checks..."
if grep -rn "AITO_INNER_DISPLAY_ID" "$DEV/fold" "$DEV/overlay-lineage" >/dev/null 2>&1; then
  echo "  [TODO]  AITO_INNER_DISPLAY_ID placeholder still present."
  echo "          Run: ./scripts/capture-contract.sh open && python3 scripts/patch-display-ids.py contract/open/dumpsys-display.txt"
  WARNINGS=$((WARNINGS + 1))
else
  echo "  [OK]    Inner display ID is populated."
fi

for pb in kernel dtb.img dtbo.img; do
  if [ ! -f "$DEV/prebuilts/$pb" ]; then
    echo "  [TODO]  device/motorola/aito/prebuilts/$pb not staged yet (extract from stock XT2453 RSA package)."
    WARNINGS=$((WARNINGS + 1))
  fi
done

echo
echo "=== Summary: $ERRORS error(s), $WARNINGS pending pre-build TODO(s) ==="
[ "$ERRORS" -eq 0 ]
