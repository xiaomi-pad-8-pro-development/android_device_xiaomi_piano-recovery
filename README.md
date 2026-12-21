# Recovery for the Xiaomi Pad 8 Pro (piano)

One tree for **TWRP**, **YARP** (TWRP 16 with the new GUI2),
**OrangeFox** R12 and **Skyward** (a recovery written in Rust, in
[`skyward/`](skyward/)).

Tested on HyperOS 4 with TWRP: touch, PIN decryption, firmware and
ROM zips, charging, backups and settings that survive a reboot. AOSP ROMs
built on either firmware use the same secure stack as the firmware itself.

```mermaid
flowchart LR
    B[boot] --> S[piano-setup.sh]
    S -->|odm has libmi_weaver| H3[HyperOS 3 secure stack]
    S -->|otherwise| H4[HyperOS 4 secure stack]
    S --> P[patch levels from installed ROM]
    P --> KM[KeyMint] --> DEC((decrypt))
    V[vendor_dlkm] -->|touch, ADSP| UI((touch, charging))
```

## Build

GitHub Actions: **Build recovery** → TWRP, YARP, OrangeFox or all three.

Locally, in a `twrp-16.0` source (classic TWRP is `bootable/recovery`
`0315dbb5`, the last commit before GUI2; YARP uses the branch head) or a
`fox_16.0` OrangeFox source:

```
git clone https://github.com/xiaomi-pad-8-pro-development/android_device_xiaomi_piano-recovery -b seventeen device/xiaomi/piano
export PIANO_YARP=1   # YARP only
export PIANO_FOX=1    # OrangeFox only
device/xiaomi/piano/tools/apply-patches.sh
source build/envsetup.sh
export ALLOW_MISSING_DEPENDENCIES=true
lunch twrp_piano-bp2a-eng
m recoveryimage
```

`tools/apply-patches.sh` applies `patches/` to every recovery,
`patches-twrp/` to TWRP and YARP, `patches-yarp/` to YARP and
`patches-fox/` to OrangeFox. `tools/ci-sync.sh` is for the GitHub runner:
it leaves out most of the clang and rust prebuilts.

### Skyward

[Skyward](https://github.com/kirklin/skyward) builds on the stock recovery
partition and runs the installed ROM's own secure services, so it needs no
copy of them. `skyward/` holds the piano device file, the patches on top of
upstream and the build script; it is AGPL-3.0 like Skyward itself, while the
rest of this tree stays Apache-2.0.

```
export ANDROID_NDK_HOME=/path/to/android-ndk-r29
skyward/build.sh            # writes skyward/out/skyward-<version>-piano.img
```

The image leaves the stock kernel out and boots with the installed ROM's,
so the touch modules it loads always match. It is landscape like TWRP.
Built on HyperOS 4 Global; HyperOS 3 should work the same way but is not
tested yet.

## Install

```
fastboot flash recovery_a recovery.img
fastboot flash recovery_b recovery.img
```

Skyward is flashed the same way. It has no kernel of its own, so it cannot
be started with `fastboot boot`; keep a TWRP image to flash back.

TWRP starts on US Central time; set yours once in Settings → Time zone.

Stock files come from the HyperOS 4 and HyperOS 3 China firmware via `tools/extract-files.py`.
