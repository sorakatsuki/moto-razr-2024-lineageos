#!/bin/bash
#
# Copyright (C) 2016 The CyanogenMod Project
# Copyright (C) 2017-2026 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#
# Proprietary blob extractor for Motorola razr 2024 / razr 50 (aito, MT6878).
# Point SRC at an unpacked RSA firmware tree created by scripts/extract-firmware.sh,
# or at a local checkout of dumps.tadiphone.dev/dumps/motorola/aito.
#

set -e

DEVICE=aito
VENDOR=motorola

MY_DIR="${BASH_SOURCE%/*}"
if [[ ! -d "${MY_DIR}" ]]; then MY_DIR="${PWD}"; fi

ANDROID_ROOT="${MY_DIR}/../../.."

HELPER="${ANDROID_ROOT}/tools/extract-utils/extract_utils.sh"
if [ ! -f "${HELPER}" ]; then
    echo "Unable to find helper script at ${HELPER}"
    echo "Make sure you run this inside a synced LineageOS tree (tools/extract-utils)."
    exit 1
fi
source "${HELPER}"

CLEAN_VENDOR=true
KANG=
SECTION=

while [ "${#}" -gt 0 ]; do
    case "${1}" in
        -n | --no-cleanup )
            CLEAN_VENDOR=false
            ;;
        -k | --kang )
            KANG="--kang"
            ;;
        -s | --section )
            SECTION="${2}"; shift
            CLEAN_VENDOR=false
            ;;
        * )
            SRC="${1}"
            ;;
    esac
    shift
done

if [ -z "${SRC}" ]; then
    SRC="adb"
fi

function blob_fixup() {
    case "${1}" in
        # Init RC fixups verified against stock aito V2UC35M.55-34-1 paths
        system_ext/etc/init/init.vtservice.rc)
            sed -i 's|start|enable|g' "${2}"
            ;;
        vendor/etc/init/android.hardware.graphics.allocator-V2-service-mediatek.rc)
            sed -i 's|android.hardware.graphics.allocator-V2-service-mediatek|mt6878/android.hardware.graphics.allocator-V2-service-mediatek.mt6878|g' "${2}"
            ;;
        vendor/etc/init/android.hardware.neuralnetworks-shim-service-mtk.rc)
            sed -i 's|start|enable|g' "${2}"
            ;;
        vendor/etc/init/vendor.mediatek.hardware.mtkpower@1.0-service.rc)
            grep -q "input" "${2}" || sed -i '/group system/s/$/ input/' "${2}"
            ;;

        # Verified aito MT6878 ELF compatibility fixups (enable shim lines once checkelf
        # confirms any missing ABI symbols against your chosen LineageOS branch)
        vendor/lib64/hw/audio.primary.mediatek.so)
            if "${PATCHELF}" --print-needed "${2}" | grep -q "libtinyxml2.so"; then
                "${PATCHELF}" --replace-needed "libtinyxml2.so" "libtinyxml2-v34.so" "${2}" || true
            fi
            ;;
        vendor/lib64/hw/mt6878/vendor.mediatek.hardware.pq_aidl-impl.so|\
        vendor/lib64/mt6878/libmmlpqImpl.so|\
        vendor/lib64/libpqxmlflagparser.so|\
        vendor/lib64/libpqxmlparser.so|\
        vendor/lib64/libsilkybrightnesscore.so|\
        vendor/lib64/librt_extamp_intf.so)
            if "${PATCHELF}" --print-needed "${2}" | grep -q "libtinyxml2.so"; then
                "${PATCHELF}" --replace-needed "libtinyxml2.so" "libtinyxml2-v34.so" "${2}" || true
            fi
            ;;
    esac
}

setup_vendor "${DEVICE}" "${VENDOR}" "${ANDROID_ROOT}" false "${CLEAN_VENDOR}"

extract "${MY_DIR}/proprietary-files.txt" "${SRC}" "${KANG}" --section "${SECTION}"

"${MY_DIR}/setup-makefiles.sh"
