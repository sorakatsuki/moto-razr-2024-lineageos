#!/usr/bin/env python3
"""
patch-display-ids.py — lock aito's real physical display addresses from `dumpsys display`.

Why this exists:
  Stock aito's vendor/usr/idc/gdx_cli_0.idc confirms the OUTER cover display address is
  `4627039422300187651` (1056x1066 @ 360 dpi), but stock ships no /vendor/etc/displayconfig/.
  Guessing the INNER display address (even off by 1) disables the main screen at boot.

Usage:
  python3 scripts/patch-display-ids.py contract/open/dumpsys-display.txt
  # or pass explicit IDs if read directly from `adb shell dumpsys SurfaceFlinger --display-id`:
  python3 scripts/patch-display-ids.py --inner <INNER_ID> [--outer 4627039422300187651]
"""

import argparse
import pathlib
import re
import sys

KNOWN_OUTER_ID = "4627039422300187651"
PLACEHOLDER = "AITO_INNER_DISPLAY_ID"


def parse_dumpsys_display(path: pathlib.Path):
    text = path.read_text(encoding="utf-8", errors="replace")
    displays = []
    # Match DisplayDeviceInfo blocks or SurfaceFlinger --display-id lines
    # 1) SurfaceFlinger format: Display 4627039422300187648 (HWC display 0): port=0 ...
    for m in re.finditer(r"Display\s+(\d{15,20})\s+\([^)]*\):([^\n]+)", text):
        displays.append({"id": m.group(1), "info": m.group(2).strip()})

    # 2) dumpsys display DisplayDeviceInfo format:
    #    DisplayDeviceInfo{"Built-in Screen": uniqueId="local:4627...", 1080 x 2640, ...}
    for m in re.finditer(
        r'DisplayDeviceInfo\{[^}]*uniqueId="local:(\d{15,20})"[^}]*?(\d+)\s*x\s*(\d+)[^}]*\}',
        text,
    ):
        displays.append(
            {
                "id": m.group(1),
                "width": int(m.group(2)),
                "height": int(m.group(3)),
                "info": m.group(0)[:140],
            }
        )

    inner_id = None
    outer_id = None
    for d in displays:
        w, h = d.get("width"), d.get("height")
        if w == 1080 and h == 2640:
            inner_id = d["id"]
        elif (w == 1056 and h == 1066) or d["id"] == KNOWN_OUTER_ID:
            outer_id = d["id"]

    # Fallback: if we saw exactly 2 unique IDs and one is KNOWN_OUTER_ID
    unique_ids = []
    for d in displays:
        if d["id"] not in unique_ids:
            unique_ids.append(d["id"])
    if not inner_id and len(unique_ids) == 2 and KNOWN_OUTER_ID in unique_ids:
        outer_id = KNOWN_OUTER_ID
        inner_id = [x for x in unique_ids if x != KNOWN_OUTER_ID][0]

    return inner_id, outer_id, unique_ids


def main():
    ap = argparse.ArgumentParser(description="Patch aito inner/outer display IDs into device tree.")
    ap.add_argument("dumpsys_file", nargs="?", type=pathlib.Path, help="Path to dumpsys-display.txt")
    ap.add_argument("--inner", help="Explicit numeric inner display ID (1080x2640)")
    ap.add_argument("--outer", default=KNOWN_OUTER_ID, help=f"Outer display ID (default: {KNOWN_OUTER_ID})")
    ap.add_argument("--dry-run", action="store_true", help="Print planned changes without writing files")
    args = ap.parse_args()

    inner_id = args.inner
    outer_id = args.outer

    if args.dumpsys_file:
        if not args.dumpsys_file.is_file():
            sys.exit(f"ERROR: file not found: {args.dumpsys_file}")
        parsed_inner, parsed_outer, seen = parse_dumpsys_display(args.dumpsys_file)
        print(f"Discovered physical display IDs in {args.dumpsys_file}: {seen}")
        if not inner_id:
            inner_id = parsed_inner
        if parsed_outer:
            outer_id = parsed_outer

    if not inner_id or not re.fullmatch(r"\d{15,20}", inner_id):
        sys.exit(
            "ERROR: Could not determine a valid 15-20 digit numeric INNER display ID.\n"
            "Capture `adb shell dumpsys display` while the phone is OPEN, or pass `--inner <ID>`."
        )
    if not re.fullmatch(r"\d{15,20}", outer_id):
        sys.exit(f"ERROR: Invalid OUTER display ID: {outer_id}")
    if inner_id == outer_id:
        sys.exit(f"ERROR: INNER and OUTER display IDs cannot be identical ({inner_id}).")

    root = pathlib.Path(__file__).resolve().parent.parent
    dev = root / "device" / "motorola" / "aito"
    layout_xml = dev / "fold" / "display_layout_configuration.xml"
    overlay_xml = dev / "overlay-lineage" / "frameworks" / "base" / "core" / "res" / "res" / "values" / "config.xml"
    inner_tmpl = dev / "fold" / "display_id_INNER.xml.template"
    inner_out = dev / "fold" / f"display_id_{inner_id}.xml"

    print(f"INNER display ID (1080x2640): {inner_id}")
    print(f"OUTER display ID (1056x1066): {outer_id}")
    if outer_id != KNOWN_OUTER_ID:
        print(f"WARNING: Outer ID ({outer_id}) differs from stock gdx_cli_0.idc ({KNOWN_OUTER_ID})!")
        print("         Also update device/motorola/aito/idc/gdx_cli_0.idc and fold/display_id_*.xml.")

    if args.dry_run:
        print("[dry-run] No files modified.")
        return

    for target in (layout_xml, overlay_xml):
        content = target.read_text(encoding="utf-8")
        if PLACEHOLDER in content:
            updated = content.replace(PLACEHOLDER, inner_id)
        else:
            # Allow re-running if already patched once
            updated = re.sub(r"(?<=<address>)\d{15,20}(?=</address>)", lambda m: inner_id if m.group(0) != outer_id else outer_id, content)
            updated = re.sub(r"(?<=local:)\d{15,20}", lambda m: inner_id if m.group(0) != outer_id else outer_id, updated)
        target.write_text(updated, encoding="utf-8")
        print(f"Updated: {target.relative_to(root)}")

    tmpl_text = inner_tmpl.read_text(encoding="utf-8")
    tmpl_text = tmpl_text.replace(
        "INNER display template for motorola aito",
        f"INNER display (local:{inner_id}) for motorola aito",
    )
    inner_out.write_text(tmpl_text, encoding="utf-8")
    print(f"Created: {inner_out.relative_to(root)}")
    print("\nDone! Re-run ./scripts/validate-tree.sh to confirm zero remaining placeholders.")


if __name__ == "__main__":
    main()
