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

# Bytes of the file at an offset, as lowercase hex
function hex_at() {
    od -An -tx1 -v -j "$(( $2 ))" -N "$(( ${#3} / 2 ))" "$1" | tr -d ' \n'
}

# Raise the flashlight from Sony's 25 mA to 150 mA (total for both LEDs): chip_vr_torch_turnon
# passes a fixed 25000 uA to chip_torch_set_current. Point its branch 2 bytes earlier and
# replace the two no-op branches and the 25000 load with a 150000 load (the XDA
# "low flashlight brightness fix" by S-trace). Patches nothing unless all the bytes match.
function torch_150ma() {
    local file="$1" branch="$2" old_branch="$3" new_branch="$4" load="$5" old_load="$6" new_load="$7"
    if [ "$(hex_at "$file" "$branch" "$old_branch")" != "$old_branch" ] ||
            [ "$(hex_at "$file" "$load" "$old_load")" != "$old_load" ]; then
        echo "${file##*/}: not the expected libcameralight, flashlight left at 25 mA" >&2
        return 0
    fi
    printf "$(sed 's/../\\x&/g' <<< "$new_branch")" | dd of="$file" bs=1 seek="$(( branch ))" conv=notrunc status=none
    printf "$(sed 's/../\\x&/g' <<< "$new_load")" | dd of="$file" bs=1 seek="$(( load ))" conv=notrunc status=none
}
