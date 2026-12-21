#!/bin/bash
# SPDX-License-Identifier: Apache-2.0
#
# Put the UEFI that tools/uefi.lock pins into DIR, as the recoveries carry it
# in /system/etc/piano-uefi: installer.zip, uninstall.zip, uninstall-clean.zip
# and SOURCE. Downloads with gh (GH_TOKEN), and stops if a zip is not the one
# the lock names.
#
#   tools/fetch-uefi.sh DIR

set -euo pipefail
[ $# = 1 ] || { echo "usage: fetch-uefi.sh DIR" >&2; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd)
lock() { sed -n "s/^$1=//p" "$HERE/uefi.lock"; }
OUT=$1
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

gh run download "$(lock run)" -R "$(lock repo)" -n "$(lock artifact)" -D "$TMP"
mkdir -p "$OUT"
for z in installer uninstall uninstall-clean; do
    echo "$(lock "$z")  $TMP/piano-uefi-$z.zip" | sha256sum -c --quiet -
    cp "$TMP/piano-uefi-$z.zip" "$OUT/$z.zip"
done
printf 'uefi_commit=%s\nuefi_run=%s\n' "$(lock commit | cut -c1-12)" "$(lock run)" > "$OUT/SOURCE"
ls -l "$OUT"
