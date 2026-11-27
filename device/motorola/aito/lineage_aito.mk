#
# Copyright (C) 2025-2026 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

# Inherit from core 64-bit telephony base
$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit_only.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base_telephony.mk)

# Enable ADPF pipeline for UI smoothness on MT6878
PRODUCT_PRODUCT_PROPERTIES += \
    persist.vendor.power.adpf.enable=true \
    ro.vendor.powerhal.adpf.enable=true

# Inherit common LineageOS phone configuration
$(call inherit-product, vendor/lineage/config/common_full_phone.mk)

# GPU (ARM Mali-G615 MC2 on MediaTek MT6878)
GPU_FREQS_PATH := /sys/devices/platform/13000000.mali/devfreq/available_frequencies
GPU_MIN_FREQ_PATH := /sys/devices/platform/13000000.mali/devfreq/min_freq

# Inherit from aito device makefile
$(call inherit-product, device/motorola/aito/device.mk)

PRODUCT_DEVICE := aito
PRODUCT_NAME := lineage_aito
PRODUCT_BRAND := motorola
PRODUCT_MODEL := motorola razr 50
PRODUCT_MANUFACTURER := motorola
DEVICE_CODENAME := aito

PRODUCT_GMS_CLIENTID_BASE := android-motorola

# Verified against stock dump V2UC35M.55-34-1; update if extracting blobs from Android 16 (W1UCS36H.96-*)
PRODUCT_BUILD_PROP_OVERRIDES += \
    BuildDesc="aito_g_sys-user 15 V2UC35M.55-34-1 f0313c release-keys" \
    BuildFingerprint=motorola/aito_g_sys/aito:15/V2UC35M.55-34-1/f0313c:user/release-keys \
    DeviceProduct=aito_g_sys
