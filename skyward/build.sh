#!/bin/bash
#
# Build Skyward for the Xiaomi Pad 8 Pro (piano).
#
#   skyward/build.sh [out dir]
#
# Needs rustup, cargo-ndk and the Android NDK r29 (ANDROID_NDK_HOME). Fetches
# the pinned upstream Skyward, applies skyward/patches, takes the stock
# recovery out of the Global OTA named in piano.toml (reading only that
# partition) and packs the image without the stock kernel, so it boots with
# the installed ROM's kernel and loads that ROM's touch modules.
#
# SPDX-License-Identifier: AGPL-3.0-only

set -euo pipefail

UPSTREAM=https://github.com/kirklin/skyward.git
TAG=v0.6.1
COMMIT=fdabdfe6ff9844f93cf4c0b193b1e454d8dbd745
# Our release on top of the upstream one. Raise it with every release.
RELEASE=1

HERE=$(cd "$(dirname "$0")" && pwd)
OUT=$(realpath -m "${1:-$HERE/out}")
SRC=$OUT/skyward
CONFIG=$HERE/piano.toml
# Xiaomi's touch launcher, the same file HyperOS installs as
# /odm/bin/touch_report_debug and the TWRP tree carries.
TOUCH_REPORT=$HERE/../recovery/root/vendor/bin/touch_report
# Its libraries, as Global OS4.0.1.0 installs them in /odm/lib64. The stock
# ramdisk links /odm/lib64 to /vendor/odm/lib64, so they go there: the
# installed vendor and odm are mounted over both and their own copies are
# used; these keep touch working when no system is installed.
TOUCH_LIBS=$HERE/../recovery/root/odm/lib64
# The Multiboot menu: the script every recovery here shares, and the UEFI
# zips it installs, which tools/fetch-uefi.sh puts in $OUT/piano-uefi.
MULTIBOOT=$HERE/../recovery/root/system/bin/piano-multiboot

: "${ANDROID_NDK_HOME:?set ANDROID_NDK_HOME to the Android NDK r29}"
command -v cargo-ndk >/dev/null || { echo "cargo-ndk is missing: cargo install cargo-ndk" >&2; exit 1; }

mkdir -p "$OUT"
if [ ! -d "$SRC/.git" ]; then
    git clone --quiet "$UPSTREAM" "$SRC"
fi
git -C "$SRC" fetch --quiet origin "refs/tags/$TAG:refs/tags/$TAG"
git -C "$SRC" checkout --quiet --force "$COMMIT"
git -C "$SRC" clean --quiet -fdx -e target
[ "$(git -C "$SRC" rev-parse "$TAG^{commit}")" = "$COMMIT" ] || { echo "$TAG is not $COMMIT" >&2; exit 1; }
git -C "$SRC" -c user.name=build -c user.email=build@localhost am --quiet "$HERE"/patches/*.patch
cp "$CONFIG" "$SRC/devices/piano.toml"

cd "$SRC"
export SKYWARD_VERSION="${TAG#v}-$RELEASE(ALXP)"
cargo ndk -t arm64-v8a --platform 30 build --release -p skyward
cargo build --release -p skyward-pack
RUSTFLAGS="-C target-feature=+crt-static" \
    cargo ndk -t arm64-v8a --platform 30 build --release -p skyward-system-init --target-dir target/system-init
cargo test --release -p skyward-config -p skyward-ui -p skyward-pack

PACK=target/release/skyward-pack
STOCK=$OUT/stock-recovery.img
if [ ! -f "$STOCK" ]; then
    "$PACK" stock --config devices/piano.toml --out "$STOCK"
fi

IMG=$OUT/skyward-${TAG#v}-$RELEASE-ALXP-piano.img
[ -f "$OUT/piano-uefi/installer.zip" ] || "$HERE/../tools/fetch-uefi.sh" "$OUT/piano-uefi"
uefi=(--file "system/bin/piano-multiboot=$MULTIBOOT")
for f in installer.zip uninstall.zip uninstall-clean.zip SOURCE; do
    uefi+=(--file "system/etc/piano-uefi/$f=$OUT/piano-uefi/$f")
done
libs=()
for lib in libtouchreport libtouchreport_alg libtouchreport_hal libtouchreport_sensor libtensorflowlite_touch_c; do
    libs+=(--file "vendor/odm/lib64/$lib.so=$TOUCH_LIBS/$lib.so")
done
"$PACK" recovery \
    --stock "$STOCK" \
    --no-kernel \
    --binary target/aarch64-linux-android/release/skyward \
    --system-init target/system-init/aarch64-linux-android/release/system-init \
    --config devices/piano.toml \
    --font resources/fonts/MiSansVF.ttf \
    --mono resources/fonts/KirkMono-Regular.ttf \
    --mono-license resources/fonts/KirkMono-OFL.txt \
    --file system/bin/touch_report="$TOUCH_REPORT" \
    "${libs[@]}" \
    "${uefi[@]}" \
    --out "$IMG"
"$PACK" list "$IMG" > "$OUT/contents.txt"
head -3 "$OUT/contents.txt"
sha256sum "$IMG"
