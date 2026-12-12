#
# Copyright (C) 2026 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

# Sourced by extract-files.sh and setup-makefiles.sh with LINEAGE_ROOT and MY_DIR set.
# Loads a private copy of extract_utils.sh with extract_utils.patch applied (from
# lineage-19.0: apks, jars and vintf fragments become PRODUCT_PACKAGES, as the vendor
# makefiles expect). The copy keeps vendor/lineage itself unmodified.

HELPER_SRC="${LINEAGE_ROOT}/vendor/lineage/build/tools/extract_utils.sh"
# RR-Q keeps the helper in vendor/rr
[ -f "${HELPER_SRC}" ] || HELPER_SRC="${LINEAGE_ROOT}/vendor/rr/build/tools/extract_utils.sh"
if [ ! -f "${HELPER_SRC}" ]; then
    echo "Unable to find helper script at ${HELPER_SRC}"
    exit 1
fi

HELPER="$(mktemp --suffix=-extract_utils.sh)"
cp "${HELPER_SRC}" "${HELPER}"
if ! grep -qF "# if line contains apk, jar or vintf fragment, it needs to be packaged" "${HELPER}"; then
    patch --quiet --no-backup-if-mismatch "${HELPER}" < "${MY_DIR}/extract_utils.patch"
fi
source "${HELPER}"
# extract_utils.sh sets its own EXIT trap, so remove the copy now: bash has read it
rm -f "${HELPER}"
