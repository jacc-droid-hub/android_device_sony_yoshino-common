#!/bin/bash
#
# Copyright (C) 2016 The CyanogenMod Project
# Copyright (C) 2017-2026 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

set -e

# Run from a device's extract-files.sh, which sets DEVICE (and DEVICE_BRINGUP_YEAR)
DEVICE_COMMON="${DEVICE_COMMON:-yoshino-common}"
VENDOR="${VENDOR:-sony}"

# Load extract_utils and do some sanity checks
MY_DIR="${BASH_SOURCE%/*}"
if [[ ! -d "${MY_DIR}" ]]; then MY_DIR="${PWD}"; fi

LINEAGE_ROOT="${MY_DIR}"/../../..

source "${MY_DIR}/helper.sh"

# Default to sanitizing the vendor folder before extraction
CLEAN_VENDOR=true

SECTION=
KANG=
ONLY_DEVICE=false

while [ "${#}" -gt 0 ]; do
    case "${1}" in
        -n | --no-cleanup )
                CLEAN_VENDOR=false
                ;;
        -k | --kang )
                KANG="--kang"
                ;;
        # Leave vendor/sony/yoshino-common alone: for a phone whose stock firmware isn't the
        # common blobs' source (they come from the XZ1 Compact, see proprietary-files.txt)
        -d | --only-device )
                ONLY_DEVICE=true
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

if [ "${ONLY_DEVICE}" != true ]; then

# Initialize the helper for common
setup_vendor "${DEVICE_COMMON}" "${VENDOR}" "${LINEAGE_ROOT}" true "${CLEAN_VENDOR}"

extract "${MY_DIR}/proprietary-files.txt" "${SRC}" \
        "${KANG}" --section "${SECTION}"

#
# Blobs fixup start
#

COMMON_BLOB_ROOT="${LINEAGE_ROOT}/vendor/${VENDOR}/${DEVICE_COMMON}/proprietary"

# Let ffu load ufs firmare files from /etc
sed -i 's/\/lib\/firmware\/ufs/\/etc\/firmware\/ufs/g' "${COMMON_BLOB_ROOT}"/vendor/bin/ffu

# Add a restorecon for /persist/wlan to taimport_vendor.rc
grep -q "restorecon /persist/wlan" "${COMMON_BLOB_ROOT}"/vendor/etc/init/taimport_vendor.rc ||
    sed -i '4 a\    restorecon /persist/wlan' "${COMMON_BLOB_ROOT}"/vendor/etc/init/taimport_vendor.rc

# Change xml version from 2.0 to 1.0
sed -i 's/version\=\"2\.0\"/version\=\"1\.0\"/g' "${COMMON_BLOB_ROOT}"/product/etc/permissions/vendor.qti.hardware.data.connection-V1.0-java.xml
sed -i 's/version\=\"2\.0\"/version\=\"1\.0\"/g' "${COMMON_BLOB_ROOT}"/product/etc/permissions/vendor.qti.hardware.data.connection-V1.1-java.xml

# Play music (app type 0x11130) through Qualcomm's SA+ chain (0x1000ffff) instead of Sony's
# (0x10002101). It has the equalizer, bass boost and virtualizer, and it is the only one the
# kernel lets them run on.
LC_ALL=C sed -i "s/\x30\x11\x01\x00\x01\x21\x00\x10/\x30\x11\x01\x00\xff\xff\x00\x10/" \
    "${COMMON_BLOB_ROOT}"/vendor/etc/acdbdata/Sony/Sony_yoshino_Global_cal.acdb

# Fix product path
function fix_product_path () {
    sed -i \
        's/\/system\/framework\//\/system\/product\/framework\//g' \
        "${COMMON_BLOB_ROOT}"/"$1"
}

fix_product_path product/etc/permissions/com.qualcomm.qti.imscmservice-V2.0-java.xml
fix_product_path product/etc/permissions/com.qualcomm.qti.imscmservice-V2.1-java.xml
fix_product_path product/etc/permissions/com.qualcomm.qti.imscmservice.xml
fix_product_path product/etc/permissions/embms.xml
fix_product_path product/etc/permissions/lpa.xml
fix_product_path product/etc/permissions/qcrilhook.xml
fix_product_path product/etc/permissions/telephonyservice.xml

#
# Blobs fixup end
#

fi

if [ -s "${MY_DIR}/../${DEVICE}/proprietary-files.txt" ]; then
    # Reinitialize the helper for device; sourcing the device script defines its device_fixups
    source "${MY_DIR}/../${DEVICE}/extract-files.sh"
    setup_vendor "${DEVICE}" "${VENDOR}" "${LINEAGE_ROOT}" false "${CLEAN_VENDOR}"

    extract "${MY_DIR}/../${DEVICE}/proprietary-files.txt" "${SRC}" \
            "${KANG}" --section "${SECTION}"

    if declare -F device_fixups > /dev/null; then
        device_fixups "${LINEAGE_ROOT}/vendor/${VENDOR}/${DEVICE}/proprietary"
    fi
fi

"${MY_DIR}/setup-makefiles.sh"
