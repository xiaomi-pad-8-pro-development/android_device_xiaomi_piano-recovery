#!/system/bin/sh
# SPDX-License-Identifier: Apache-2.0
#
# OrangeFox runs this after it flashes a ROM ($1 is the zip). The ROM wrote
# a boot image without the UEFI to one slot; put it back while the other
# slot still has it (piano-multiboot keep). TWRP and YARP call
# piano-multiboot from their own install code instead.
out=$(/system/bin/piano-multiboot keep --quiet 2>&1)
[ -z "$out" ] || echo "I:piano-multiboot: $out" >> /tmp/recovery.log
exit 0
