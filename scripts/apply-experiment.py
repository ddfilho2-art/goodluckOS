#!/usr/bin/env python3
"""Apply narrowly scoped, fail-closed experiments to a pinned goodluckOS checkout."""
from pathlib import Path
import sys

if len(sys.argv) != 2:
    raise SystemExit("usage: apply-experiment.py <upstream-checkout>")

root = Path(sys.argv[1])

def replace_once(relative_path: str, old: str, new: str) -> None:
    path = root / relative_path
    source = path.read_text(encoding="utf-8")
    count = source.count(old)
    if count != 1:
        raise SystemExit(
            f"{relative_path}: expected exactly one occurrence of {old!r}; found {count}"
        )
    path.write_text(source.replace(old, new, 1), encoding="utf-8")

replace_once(
    "rootfs/Dockerfile",
    "RUN git clone --depth 1 -b 2026.08-rc2 https://gitlab.com/buildroot.org/buildroot.git buildroot",
    "RUN git clone --depth 1 -b 2026.11 https://gitlab.com/buildroot.org/buildroot.git buildroot",
)

replace_once(
    "rootfs/configs/goodluck_defconfig",
    "BR2_PACKAGE_MESA3D_GALLIUM_DRIVER_LIMA=y\n",
    "BR2_PACKAGE_MESA3D_GALLIUM_DRIVER_LIMA=y\nBR2_PACKAGE_MESA3D_GALLIUM_DRIVER_SOFTPIPE=y\n",
)

dockerfile = (root / "rootfs/Dockerfile").read_text(encoding="utf-8")
config = (root / "rootfs/configs/goodluck_defconfig").read_text(encoding="utf-8")
assert "2026.11" in dockerfile
assert "BR2_PACKAGE_MESA3D_GALLIUM_DRIVER_SOFTPIPE=y" in config
assert "BR2_PACKAGE_MESA3D_GALLIUM_DRIVER_LIMA=y" in config
print("Experimental changes applied and verified.")
