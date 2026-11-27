# Motorola Razr 2024 / Razr 50 (`aito`) — LineageOS Bring-Up Workspace

Unofficial LineageOS 23.2 (Android 16) bring-up workspace for the **base Motorola Razr 2024 / Razr 50** (`aito`, `XT2453-*`, MediaTek **MT6878 / Dimensity 7300X**).

> **Status: Initial bring-up scaffold — NOT yet compiled or boot-tested on hardware.**
> Proprietary vendor blobs (`vendor/motorola/aito`) and prebuilt boot images (`prebuilts/kernel`, `dtb.img`, `dtbo.img`) are intentionally omitted and must be extracted from your own XT2453 Motorola stock firmware package.

---

## Critical Host Finding (Windows on ARM64 / `aarch64` WSL2)

Your current machine runs **Windows on ARM64 (`aarch64` WSL2)** with **15 GB RAM + 8 GB swap** and **~215 GB free on `C:\`**:

- **What you CAN do on this machine:** Author device-tree/overlay changes, run `scripts/capture-contract.sh` over ADB, unpack Motorola RSA firmware (`scripts/extract-firmware.sh`), run `scripts/patch-display-ids.py` and `scripts/validate-tree.sh`, and flash built images via `fastboot`.
- **What REQUIRES an `x86_64` Linux build machine / cloud VM:** Running `repo sync` + `brunch aito`. Official AOSP/LineageOS prebuilts (`soong`, `clang`, `build-tools`) only ship `linux-x86_64` binaries, and a full LineageOS 23.2 checkout + `out/` requires **~400 GB SSD** and **32 GB+ RAM** (or 16 GB RAM + 32 GB swap).

Run `./scripts/check-build-host.sh` on any Linux host to verify readiness before syncing.

---

## Hardware Provenance & Architecture

Every hardware value in `device/motorola/aito` is grounded in verified upstream sources rather than guessed from another handset:

| Component | Source | Verified `aito` Details |
| :--- | :--- | :--- |
| **Platform / SoC** | `aito` dump (`V2UC35M.55-34-1`) + `akshat4763/android_device_motorola_vienna` | MediaTek **MT6878** (Dimensity 7300X), ARM Mali-G615 MC2, UFS `112b0000.ufshci`, USB `11201000.usb0` |
| **Kernel & Modules** | `MotorolaMobilityLLC` GitHub (`kernel-mtk` + 12 module repos) | Official Android 16 release tag **`MMI-W1UCS36H.96-35-8-9`** |
| **Inner Display** | Stock `aito` RRO APKs (`framework-res`, `SystemUI`, `MotoFrameworkResOverlayDeviceConfigAito`) | 6.9" pOLED, `1080x2640 @ 420 dpi`, `24-120 Hz`, `100px` rounded corners (`32px` SystemUI content padding), punch-hole `M -45,0 L 45,0 L 45,108 L -45,108 Z`, crease `fold-[0,1320,1080,1320]` |
| **Outer Cover Display** | Stock `vendor/usr/idc/gdx_cli_0.idc` + `aito` RRO APKs | 3.6" pOLED, `1056x1066 @ 360 dpi`, `60-90 Hz`, verified address **`local:4627039422300187651`** |
| **Fold States & FlipCalls** | Stock `aito` `device_state_configuration.xml` + `drabikp/android_device_motorola_arcfox` | States `0..6` (`CLOSED_HALL`..`OPENED_HALL`), `com.motorola.sensor.hinge_posture` (`"Hinge Posture  Wakeup"`), wake-on-unfold + sleep-on-fold fixes, `AitoFlipCalls` (`org.lineageos.aito.flipcalls`) |
| **Biometrics & eSIM** | Stock `aito` `framework-res` RRO | **Side-mounted fingerprint (SFPS)** (`config_sfps_sensor_props_0`, NOT UDFPS); soldered eUICC in slot `1` (`AitoEuiccOverlay`) |
| **Rootdir, Fstab & VINTF** | Stock `aito` dump (`user-15-V2UC35.55-34-1-76915e-release-keys`) | All 22 `rootdir/bin/*.sh`, 31 `rootdir/etc/*.rc`, `fstab.mt6878`, `manifest.xml`, `compatibility_matrix.xml`, `sensors/hals.conf`, `public.libraries.txt`, 30 media/audio/seccomp/wifi configs |

> **Safety Warning:** Never flash boot, kernel, vendor, or firmware images built for the **Razr+ 2024 / Razr 50 Ultra (`arcfox`, Snapdragon SM8635)** onto the base **Razr 2024 (`aito`, MediaTek MT6878)**. Only pure AOSP XML/Java patterns (fold configs, overlays, `FlipCalls`, `eUICC` RRO) are shared across the two models.

---

## Workspace Layout

```text
.
├── README.md
├── local_manifests/
│   └── aito.xml                     # LineageOS 23.2 manifest (MTK/Moto HALs + 13 MMI-W1UCS36H.96-35-8-9 kernel repos)
├── scripts/
│   ├── capture-contract.sh          # Read-only ADB hardware capture across closed / half / open / tent
│   ├── patch-display-ids.py         # Locks exact INNER display ID from dumpsys display into fold/ & overlay XMLs
│   ├── extract-firmware.sh          # Unpacks Motorola RSA sparsechunks + EROFS/EXT4 partitions + boot prebuilts
│   ├── check-build-host.sh          # Verifies x86_64 arch, RAM/swap, disk space, and build tools
│   └── validate-tree.sh             # Validates XMLs, bash syntax, rootdir modules, Makefile paths, and TODOs
└── device/motorola/aito/            # Complete starter LineageOS device tree for motorola/aito
```

---

## Step-by-Step Bring-Up Workflow

### Step 1 — Capture Your Handset's Hardware Contract (Do This First!)
On stock Android with **USB Debugging** enabled, connect your Moto Razr 2024 (`XT2453`) and run:

```bash
./scripts/capture-contract.sh open
./scripts/capture-contract.sh half
./scripts/capture-contract.sh tent
./scripts/capture-contract.sh closed
```

Then lock the **exact inner physical display address** into `device/motorola/aito`:

```bash
python3 scripts/patch-display-ids.py contract/open/dumpsys-display.txt
./scripts/validate-tree.sh
```

Also reboot to bootloader and verify your exact `super` partition byte size (compare against `BOARD_SUPER_PARTITION_SIZE` in `device/motorola/aito/BoardConfig.mk`):

```bash
fastboot getvar partition-size:super
```

### Step 2 — Unpack Your Official Stock RSA Firmware
1. Download the matching stock firmware for your exact `XT2453-*` variant via Motorola's **Software Fix / Rescue and Smart Assistant (RSA)** (cached under `C:\ProgramData\RSA\Download\RomFiles\`).
2. Unpack it in WSL/Linux:
   ```bash
   ./scripts/extract-firmware.sh "/mnt/c/ProgramData/RSA/Download/RomFiles/<AITO_ROM_DIR>" ~/android/firmware/aito
   ```
3. Stage `kernel`, `dtb.img`, and `dtbo.img` into `device/motorola/aito/prebuilts/` for initial bring-up (`TARGET_FORCE_PREBUILT_KERNEL ?= true`).

### Step 3 — Sync LineageOS 23.2 & Extract Blobs (on an `x86_64` Linux Build Host)
```bash
mkdir -p ~/android/lineage-aito && cd ~/android/lineage-aito
repo init -u https://github.com/LineageOS/android.git -b lineage-23.2 --git-lfs
mkdir -p .repo/local_manifests
cp /path/to/local_manifests/aito.xml .repo/local_manifests/
repo sync -c -j8 --force-sync --no-clone-bundle --no-tags

# Copy this device tree into the synced LineageOS root
cp -a /path/to/device/motorola/aito device/motorola/aito

# Extract proprietary blobs into vendor/motorola/aito
cd device/motorola/aito
./extract-files.sh ~/android/firmware/aito/extracted
cd ~/android/lineage-aito
```

### Step 4 — First Bring-Up Compile
```bash
source build/envsetup.sh
breakfast aito
mka bootimage vendorbootimage initbootimage dtboimage
# Once boot images build cleanly, compile the full ROM:
brunch aito
```

> **Tip from `arcfox`:** Always use `breakfast aito` (never a guessed `lunch` release-config target) so LineageOS selects the right release flags. Build clean releases from an empty `out/`.

### Step 5 — Iterative Hardware Bring-Up Checklist
1. **Bootloader / Kernel Handoff:** Boot stock-prebuilt `boot`/`vendor_boot` + LineageOS `init_boot` + `system` first to get `adb logcat` / `dmesg` early.
2. **ELF / ABI Audit:** Run LineageOS checkelf on `vendor/motorola/aito`; add any missing ABI shims (`libui-v34`, `libtinyxml2-v34`, `libprocessgroup_shim`, `libbase_shim`) to `extract-files.sh` + `device.mk` only where linker errors actually appear.
3. **Display & Fold Validation:** Confirm `dumpsys display` shows both inner (`1080x2640`) and outer (`1056x1066`, `local:4627039422300187651`) with `FLAG_OWN_CONTENT_ONLY`, and verify `dumpsys device_state` transitions across `0..6`.
4. **Source Kernel Switch:** Once userspace boots cleanly on prebuilt kernel, switch `TARGET_FORCE_PREBUILT_KERNEL := false` and wire `kernel/motorola/mt6878` + the 12 `mt6878-modules/*` repos synced by `local_manifests/aito.xml`.
5. **SELinux Enforcing:** Audit `avc: denied` logs from `dmesg`/`logcat`, refine `sepolicy/vendor/`, and remove `androidboot.selinux=permissive` from `BoardConfig.mk`.
