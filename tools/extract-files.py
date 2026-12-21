#!/usr/bin/env python3
"""Copy the files listed in proprietary-files.txt out of stock firmware dumps.

usage: extract-files.py <hyperos4-dump> [<hyperos3-dump>]

Each dump is an unpacked firmware (vendor/, odm/, ...). Common files and the
[hos4] section come from the HyperOS 4 dump, the [hos3] section from the
HyperOS 3 dump. Without a HyperOS 3 dump the [hos3] files in the tree are
kept as they are. A line "src:dst" takes src from the dump and writes it as
dst. Every file the list writes is replaced, so the result matches the list,
and proprietary-files.sha1 records what each one is.
"""
import hashlib
import shutil
import sys
from pathlib import Path

tree = Path(__file__).resolve().parent.parent
root = tree / "recovery" / "root"
if len(sys.argv) not in (2, 3):
    sys.exit(__doc__.strip().splitlines()[2])
# Our own files among the extracted ones, which a run keeps.
OURS = {
    "vendor/etc/init/piano-recovery.rc",
    "vendor/etc/vintf/manifest/android.hardware.gatekeeper-service-qti.xml",
}
dumps = {"hos4": Path(sys.argv[1])}
if len(sys.argv) == 3:
    dumps["hos3"] = Path(sys.argv[2])


def entries():
    section = None
    for line in (tree / "proprietary-files.txt").read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("["):
            section = line.strip("[]")
            continue
        src, _, dst = line.partition(":")
        yield section, src, dst or src


def target(section, dst):
    return root / ("variant/" + section if section else "") / dst


# Read every source first, so a missing file stops the run before the tree
# is touched.
files = []
for section, src, dst in entries():
    dump = dumps.get(section or "hos4")
    path = target(section, dst)
    if dump is None:
        if not path.is_file():
            sys.exit(f"{path.relative_to(tree)} is not in the tree and no {section} dump was given")
        files.append((path, path.read_bytes(), "/bin/" in dst))
        continue
    if not (dump / src).is_file():
        sys.exit(f"{src} is not in {dump}")
    files.append((path, (dump / src).read_bytes(), "/bin/" in dst))

for d in [root / "vendor", root / "odm", root / "lib" / "firmware"] + [root / "variant" / s for s in dumps]:
    for p in d.rglob("*") if d.exists() else []:
        # Our own files under vendor/ stay.
        if p.is_file() and p.relative_to(root).as_posix() not in OURS:
            p.unlink()

records = []
for path, data, executable in files:
    if path.relative_to(root).as_posix() == "vendor/etc/ueventd.rc":
        # Recovery has no first-stage firmware mount of its own, so point
        # ueventd at the modem image (mounted by init.recovery.qcom.rc), the
        # stock vendor firmware and the touch firmware under /odm.
        data = data.replace(
            b"# firmware_directories /vendor/firmware_mnt/image/ /vendor/modem_firmware/image/",
            b"firmware_directories /vendor/firmware_mnt/image/ /vendor/firmware/ /odm/firmware/")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)
    path.chmod(0o755 if executable else 0o644)
    records.append(f"{hashlib.sha1(data).hexdigest()}  {path.relative_to(tree)}")

(tree / "proprietary-files.sha1").write_text("\n".join(records) + "\n")
print(f"{len(records)} files")
