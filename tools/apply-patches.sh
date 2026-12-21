#!/usr/bin/env bash
# Apply the recovery source fixes from the top of a recovery source.
#
# patches/<set>/<project path>/*.patch, by set:
#   common   every build
#   twrp     TWRP and YARP, whose bootable/recovery and update_engine
#            OrangeFox replaces with its own
#   classic  classic TWRP only (YARP already has them)
#   yarp     YARP only (PIANO_YARP=1), for its GUI2 code
#   fox      OrangeFox only (PIANO_FOX=1)
# Patches that are already applied are skipped, so a rerun is harmless.
set -eo pipefail
tree=$(cd "$(dirname "$0")/.." && pwd)
sets=common
if [ -n "${PIANO_FOX:-}" ]; then
    sets="$sets fox"
elif [ -n "${PIANO_YARP:-}" ]; then
    sets="$sets twrp yarp"
else
    sets="$sets twrp classic"
fi
for set in $sets; do
    patches=$tree/patches/$set
    [ -d "$patches" ] || continue
    find "$patches" -name '*.patch' | sort | while read -r f; do
        p=$(dirname "${f#"$patches"/}")
        git -C "$p" apply --reverse --check "$f" 2>/dev/null && continue
        git -C "$p" apply "$f" || { echo "cannot apply ${f#"$tree"/}" >&2; exit 1; }
    done
done
