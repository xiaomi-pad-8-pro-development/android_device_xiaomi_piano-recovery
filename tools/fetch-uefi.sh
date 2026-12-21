#!/bin/bash
# SPDX-License-Identifier: Apache-2.0
#
# Put the UEFI that tools/uefi.lock pins into DIR, as the recoveries carry it
# in /system/etc/piano-uefi: installer.zip, uninstall.zip, uninstall-clean.zip
# and SOURCE. Downloads with gh (GH_TOKEN), and stops if a zip is not the one
# the lock names. With --latest it takes the newest successful build of the
# UEFI's main branch instead, for test builds: untested, and not checked
# against the lock, but SOURCE still names the run and commit it came from.
#
#   tools/fetch-uefi.sh [--latest] DIR

set -euo pipefail
latest=
[ "${1:-}" = --latest ] && { latest=1; shift; }
[ $# = 1 ] || { echo "usage: fetch-uefi.sh [--latest] DIR" >&2; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd)
lock() { sed -n "s/^$1=//p" "$HERE/uefi.lock"; }
OUT=$1
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

run=$(lock run) commit=$(lock commit)
if [ -n "$latest" ]; then
    newest() {
        gh run list -R "$(lock repo)" "$@" -s success -L 1 \
            --json databaseId,headSha --jq '.[0] // empty | "\(.databaseId) \(.headSha)"'
    }
    read -r run commit < <(newest -b main) || true
    if [ -z "${run:-}" ]; then
        echo "warning: no successful UEFI build on main; taking the newest on any branch" >&2
        read -r run commit < <(newest) || true
    fi
    [ -n "${run:-}" ] || { echo "no successful UEFI build" >&2; exit 1; }
fi
gh run download "$run" -R "$(lock repo)" -n "$(lock artifact)" -D "$TMP"
mkdir -p "$OUT"
for z in installer uninstall uninstall-clean; do
    [ -n "$latest" ] || echo "$(lock "$z")  $TMP/piano-uefi-$z.zip" | sha256sum -c --quiet -
    cp "$TMP/piano-uefi-$z.zip" "$OUT/$z.zip"
done
printf 'uefi_commit=%s\nuefi_run=%s\nuefi_build=%s\n' "$(echo "$commit" | cut -c1-12)" "$run" \
    "$([ -n "$latest" ] && echo latest || echo pinned)" > "$OUT/SOURCE"
ls -l "$OUT"
