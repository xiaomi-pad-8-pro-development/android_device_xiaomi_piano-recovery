#!/system/bin/sh
#
# Prepare the secure stack for the ROM installed in the active slot.
#
# One recovery image serves HyperOS 3 (Android 16), HyperOS 4 (Android 17)
# and the AOSP ROMs built on either firmware:
#
# - Weaver, ssgtzd, batterysecret and a few of their libraries differ between
#   the two firmware generations. Both sets are in /variant; the one matching
#   the installed odm is copied over the common files.
# - KeyMint binds key blobs to the OS version and patch levels it is started
#   with, and refuses or upgrades blobs when they differ from the installed
#   ROM. Read the real values from the installed system and vendor before
#   KeyMint starts. If they cannot be read, the build-time values stay; they
#   are deliberately old, so a mismatch fails to decrypt instead of upgrading
#   the ROM's keys.

LOG_TAG=piano-setup
SLOT=$(getprop ro.boot.slot_suffix)
MNT=/tmp/piano

log_msg() {
    echo "I:${LOG_TAG}: $1" >> /tmp/recovery.log
    echo "${LOG_TAG}: $1" > /dev/kmsg
}

# First match only: build.prop may repeat a key and init keeps the first.
read_prop() {
    grep -m1 "^$2=" "$1" 2>/dev/null | cut -d= -f2-
}

mount_ro() {
    dev=/dev/block/mapper/$1${SLOT}
    mkdir -p "${MNT}/$1"
    i=0
    while [ ! -e "${dev}" ] && [ "${i}" -lt 10 ]; do
        sleep 1
        i=$((i + 1))
    done
    # Stock firmware ships erofs; some custom ROMs use ext4.
    mount -t erofs -o ro "${dev}" "${MNT}/$1" 2>/dev/null ||
        mount -t ext4 -o ro "${dev}" "${MNT}/$1" 2>/dev/null ||
        log_msg "cannot mount ${dev}"
}

set_prop() {
    if [ -z "$2" ]; then
        log_msg "$1 not found in the installed ROM, keeping $(getprop "$1")"
        return
    fi
    resetprop "$1" "$2"
    log_msg "$1=$2"
}

# Start a service and wait for init to report it running. A start can be
# refused while TWRP briefly mounts over /vendor, so retry it.
start_service() {
    i=0
    while [ "${i}" -lt 30 ]; do
        [ "$(getprop "init.svc.$1")" = running ] && return 0
        setprop ctl.start "$1"
        sleep 1
        i=$((i + 1))
    done
    log_msg "$1 did not start"
    return 1
}

mount_ro vendor
mount_ro odm
mount_ro system

# Both generations report the same vendor SDK, so tell them apart by the
# Weaver library that only the HyperOS 3 odm ships. Custom ROMs carry the
# stock odm of the firmware they are built on.
if [ -f "${MNT}/odm/lib64/libmi_weaver.so" ]; then
    variant=hos3
else
    variant=hos4
fi
log_msg "using the ${variant} secure stack"
# init mounts persist in on fs; mount it again if the recovery dropped it.
grep -q " /mnt/vendor/persist " /proc/mounts ||
    mount -t ext4 -o noatime,nosuid,nodev /dev/block/bootdevice/by-name/persist /mnt/vendor/persist

# piano-stage.sh bound the ramdisk /vendor and /odm under /twrplib, where the
# services run from; copy there, so files never land on an installed
# partition the recovery has mounted over /vendor or /odm.
cp -a /variant/${variant}/. /twrplib/
# Prebuilt files in the recovery ramdisk can lose their executable bit.
chmod 0755 /twrplib/vendor/bin/* /twrplib/vendor/bin/hw/* /twrplib/odm/bin/hw/*

# ssgtzd loads the trusted applications from /vendor/firmware_mnt. The
# recovery unmounts it with /vendor when it releases the installed vendor.
if [ ! -d /vendor/firmware_mnt/image ]; then
    mount -t vfat -o ro,shortname=lower,uid=1000,gid=1000,dmask=227,fmask=337 \
        /dev/block/bootdevice/by-name/modem${SLOT} /vendor/firmware_mnt ||
        log_msg "cannot mount the modem image"
fi

set_prop ro.build.version.release \
    "$(read_prop "${MNT}/system/system/build.prop" ro.build.version.release)"
set_prop ro.build.version.security_patch \
    "$(read_prop "${MNT}/system/system/build.prop" ro.build.version.security_patch)"
set_prop ro.vendor.build.security_patch \
    "$(read_prop "${MNT}/vendor/build.prop" ro.vendor.build.security_patch)"

umount "${MNT}/system" 2>/dev/null
umount "${MNT}/odm" 2>/dev/null
umount "${MNT}/vendor" 2>/dev/null

# Charging and the battery readout need the ADSP. The kernel cannot read
# its firmware in place (the modem image is 0440 system), so copy it to
# /lib/firmware, which the kernel always searches.
for f in /firmware/image/adsp*; do
    [ -f "${f}" ] || continue
    cp "${f}" /lib/firmware/ && chmod 0644 "/lib/firmware/${f##*/}"
done
# HyperOS 4 exposes boot_adsp even when that loader cannot read the
# ADSP state. Use the named remote processor directly when available.
start_adsp() {
    for r in /sys/class/remoteproc/remoteproc*; do
        [ -r "${r}/name" ] || continue
        [ "$(cat "${r}/name")" = 3000000.remoteproc-adsp ] || continue
        state=$(cat "${r}/state")
        [ "$state" = running ] && return 0
        if [ "$state" != offline ]; then
            log_msg "skipping ADSP start in state $state"
            return 1
        fi
        if echo start > "${r}/state"; then
            log_msg "ADSP start requested via remoteproc"
            return 0
        fi
        log_msg "cannot start ADSP via remoteproc"
        break
    done
    # Older kernels may only expose the Qualcomm loader.
    if [ -e /sys/kernel/boot_adsp/boot ] && echo 1 > /sys/kernel/boot_adsp/boot; then
        log_msg "ADSP start requested via boot_adsp"
        return 0
    fi
    log_msg "no working ADSP loader"
    return 1
}
start_adsp

# KeyMint first: metadata decryption needs only KeyMint, and TWRP gives it a
# limited wait.
start_service vendor.keymint-qti
# OrangeFox decrypts once this says how KeyMint went: ready, or failed, so a
# KeyMint that will not come is not waited for.
if [ "$(getprop init.svc.vendor.keymint-qti)" = running ]; then
    setprop piano.keymint ready
else
    setprop piano.keymint failed
fi
start_service vendor.gatekeeper_default
# ssgtzd loads the Weaver trusted app. Without a lock screen credential the
# recovery reads the Weaver slot as soon as it starts; if Weaver opens its
# session before the loader is up the app fails with 0xffff0007 and stays in
# that state until the next reboot, so wait for ssgtzd first.
start_service vendor.ssgtzd
i=0
while ! logcat -d -s ssgtzd 2>/dev/null | grep -q "start_modem_opener_service is completed" &&
        [ "${i}" -lt 15 ]; do
    sleep 1
    i=$((i + 1))
done
start_service odm.weaver
start_service vendor.batterysecret
start_service vendor.touch_report
setprop piano.setup.done 1
