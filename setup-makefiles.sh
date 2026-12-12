#!/bin/bash
#
# Copyright (C) 2017-2026 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

set -e

DEVICE_COMMON="${DEVICE_COMMON:-yoshino-common}"
VENDOR="${VENDOR:-sony}"

INITIAL_COPYRIGHT_YEAR=2017

# Load extract_utils and do some sanity checks
MY_DIR="${BASH_SOURCE%/*}"
if [[ ! -d "${MY_DIR}" ]]; then MY_DIR="${PWD}"; fi

LINEAGE_ROOT="${MY_DIR}/../../.."

source "${MY_DIR}/helper.sh"

# Initialize the helper for common
setup_vendor "${DEVICE_COMMON}" "${VENDOR}" "${LINEAGE_ROOT}" true

# Copyright headers and guards
write_headers "lilac poplar poplar_canada poplar_dsds poplar_kddi maple maple_dsds"

write_makefiles "${MY_DIR}/proprietary-files.txt" true

# Remove entry for Sony stock camera from Android.bp
sed -zi 's/\nandroid_app_import {\n\tname: "SemcCameraUI-xxhdpi-release",\n\towner: "sony",\n\tapk: "proprietary\/priv-app\/SemcCameraUI-xxhdpi-release\/SemcCameraUI-xxhdpi-release.apk",\n\tcertificate: "platform",\n\tdex_preopt: {\n\t\tenabled: false,\n\t},\n\tprivileged: true,\n}\n//g' "$ANDROIDBP"

# Add Sony stock camera to Android.mk for dex preopting
cat << EOF2 >> "$ANDROIDMK"
include \$(CLEAR_VARS)
LOCAL_MODULE := SemcCameraUI-xxhdpi-release
LOCAL_MODULE_TAGS := optional
LOCAL_SRC_FILES := proprietary/priv-app/SemcCameraUI-xxhdpi-release/SemcCameraUI-xxhdpi-release.apk
LOCAL_CERTIFICATE := platform
LOCAL_MODULE_CLASS := APPS
LOCAL_PRIVILEGED_MODULE := true
include \$(BUILD_PREBUILT)

EOF2

# Finish
write_footers

if [ -s "${MY_DIR}/../${DEVICE}/proprietary-files.txt" ]; then
    # Reinitialize the helper for device
    INITIAL_COPYRIGHT_YEAR="${DEVICE_BRINGUP_YEAR}"
    setup_vendor "${DEVICE}" "${VENDOR}" "${LINEAGE_ROOT}" false

    # Copyright headers and guards
    write_headers

    # The standard device blobs
    write_makefiles "${MY_DIR}/../${DEVICE}/proprietary-files.txt" true

    # Finish
    write_footers
fi
