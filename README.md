# Recovery for the Xiaomi Pad 8 Pro (piano)

One tree, four recoveries, all in landscape, for HyperOS 3, HyperOS 4 and
AOSP ROMs built on that firmware.

| Recovery | What it is | Pick it if |
|---|---|---|
| **TWRP** | Classic TWRP 16 | You want the one everyone knows. Tested most. |
| **YARP** | TWRP 16 with the new GUI2 | You want TWRP with a newer look. |
| **OrangeFox** | OrangeFox R12 | You like OrangeFox's tools and themes. |
| **Skyward** | A recovery written in Rust | You want something small and fast. New, still in testing. |

Tested with TWRP on HyperOS 4: touch, PIN decryption, firmware and ROM
zips, charging, backups and settings that survive a reboot. On EvolutionX:
touch and decryption.

## Install

From the bootloader, after backing up anything you care about:

```
fastboot flash recovery_a recovery.img
fastboot flash recovery_b recovery.img
fastboot reboot recovery
```

None of them carry a kernel: they boot with the installed ROM's kernel, so
the touch and charging modules they load always match it. For the same
reason they cannot be started with `fastboot boot`.

TWRP starts on US Central time; set yours once in Settings → Time zone.

## How decryption works

```mermaid
flowchart LR
    B[boot] --> S[piano-setup.sh]
    S -->|odm has libmi_weaver| H3[HyperOS 3 secure stack]
    S -->|otherwise| H4[HyperOS 4 secure stack]
    S --> P[patch levels from installed ROM]
    P --> KM[KeyMint] --> DEC((decrypt))
    V[vendor_dlkm] -->|touch, ADSP| UI((touch, charging))
```

TWRP, YARP and OrangeFox carry the stock secure programs in their ramdisk,
a HyperOS 3 and a HyperOS 4 set, and `piano-setup.sh` picks the one that
matches the installed odm. It reads the installed ROM's version and patch
levels before KeyMint starts, so KeyMint never upgrades the ROM's keys.
Skyward carries none: it runs the installed ROM's own. It carries only
Xiaomi's touch launcher, which HyperOS installs and custom ROMs leave out.

## Multiboot

Every recovery here carries the UEFI of
[android_device_xiaomi_piano-uefi](https://github.com/xiaomi-pad-8-pro-development/android_device_xiaomi_piano-uefi)
(the zips `tools/uefi.lock` pins, in `/system/etc/piano-uefi`) and the same
script to manage it, `piano-multiboot`:

| Command | What it does |
| --- | --- |
| `status` | Is there an ESP, is Visor on it, and do boot_a/boot_b carry the selector |
| `list` | Visor's entries |
| `default TITLE` | The entry Visor starts when its timer ends |
| `remove-entry FILE` | Deletes an entry (never Android); a copy is kept |
| `install` | Installs, updates or repairs the UEFI (after a ROM flash took the selector out) |
| `uninstall` | Takes the selector out of boot_a/boot_b; the ESP and its systems stay |
| `uninstall-full` | Also deletes the ESP the installer made and gives its room back to data |
| `backup-esp` | Copies the ESP's files to the storage |

Changes need the data partition decrypted: the boot, partition table and
ESP backups go to `/sdcard/piano-uefi`.

## Layout

```
BoardConfig.mk device.mk ...      TWRP, YARP and OrangeFox device files
recovery.fstab
recovery/root/                    their ramdisk: our scripts and rc files,
                                  and the stock files listed below
proprietary-files.txt             the stock files, and where each one goes
proprietary-files.sha1            what each one is
patches/{common,twrp,classic,yarp,fox}/
                                  recovery source fixes, by recovery
skyward/                          Skyward: device file, patches, build script
tools/                            extract-files.py, apply-patches.sh, ci-sync.sh,
                                  fetch-uefi.sh and uefi.lock (the bundled UEFI)
```

`skyward/` is AGPL-3.0 like Skyward itself; the rest is Apache-2.0.

## Build

GitHub Actions: **Build recovery** → TWRP, YARP, OrangeFox, Skyward or all.

### TWRP, YARP, OrangeFox

In a `twrp-16.0` source (classic TWRP is `bootable/recovery` `0315dbb5`,
the last commit before GUI2; YARP uses the branch head) or a `fox_16.0`
OrangeFox source:

```
git clone https://github.com/xiaomi-pad-8-pro-development/android_device_xiaomi_piano-recovery -b main device/xiaomi/piano
export PIANO_YARP=1   # YARP only
export PIANO_FOX=1    # OrangeFox only
device/xiaomi/piano/tools/apply-patches.sh
source build/envsetup.sh
export ALLOW_MISSING_DEPENDENCIES=true
lunch twrp_piano-bp2a-eng
m recoveryimage
```

`tools/ci-sync.sh` is for the GitHub runner: it leaves out most of the clang
and rust prebuilts.

### Skyward

Needs rustup, `cargo-ndk` and the Android NDK r29:

```
export ANDROID_NDK_HOME=/path/to/android-ndk-r29
skyward/build.sh            # writes skyward/out/skyward-<version>-<release>-ALXP-piano.img
```

It fetches upstream [Skyward](https://github.com/kirklin/skyward) at a
pinned release, applies `skyward/patches/`, takes the stock recovery out of
the Global OTA that `skyward/piano.toml` names and packs the image.
HyperOS 3 should work the same way but is not tested yet.

## Stock files

```
tools/extract-files.py <HyperOS 4 dump> [<HyperOS 3 dump>]
```

Common and HyperOS 4 files come from HyperOS 4 Global OS4.0.1.0.XPYMIXM,
the firmware the piano ROMs are built on; the HyperOS 3 set from China
OS3.0.307.0.WPYCNXM. Without a HyperOS 3 dump the HyperOS 3 files are kept.
