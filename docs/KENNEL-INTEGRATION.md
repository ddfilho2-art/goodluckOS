# Kennel frontend integration

## What is bundled

The HOME payload includes the upstream GoodLuckOS build of **kennel v1.2.0** from
[ rincewindcz/kennel ](https://github.com/rincewindcz/kennel). The pinned release asset is
`kennel-glos.zip`, SHA-256:

`682bdc383984f334d5841071cca98cf303e6950206e47a913fdb6dc6e3775be7`

The build script downloads that exact release asset (or accepts a local copy through
`KENNEL_GLOS_ZIP`), validates the digest, rejects unsafe ZIP paths/symlinks, checks the
required launcher and executables, and then includes the files in `home/out/home.tar`.
The upstream MIT license is copied into `ports/kennel/LICENSE`; upstream font and icon
license notices are preserved from the release package.

## Why it is an optional HOME component

Kennel replaces Puppy as the user-facing launcher but uses the existing GoodLuckOS
`.puppy` entries and ROM folders. It is therefore installed on the HOME partition,
not as a separate Buildroot package. The current rootfs configuration already contains
SDL3, SDL3_ttf, ALSA and the other GoodLuckOS runtime components required by its
GoodLuckOS build.

The build deliberately does **not** replace `~/.local/launcher.sh` and does not select
Kennel as the boot launcher. Puppy remains the default on a fresh card. The user can
open `kennel` from the System category, verify the interface and controls, then choose
**Settings > Launcher at boot > kennel**. Kennel's launcher setting can switch back to Puppy;
its launcher script also falls back to Puppy if Kennel exits with an error.

## Scope and validation boundary

This integration changes only the generated HOME payload and its CI artifact. It does
not change the kernel, device tree, RAM declaration, panel selection, Lima/Mesa settings,
USB configuration or CPU clocks. Rhododendron + Panel 2 remains a physical-device test
target; a successful CI build does not prove that display timing or input mappings work
on that particular panel.

The full bootable SD image is still a separate deliverable because the bootloader area
must be sourced and validated independently. The HOME and rootfs archives are component
artifacts, not a complete flashable image.
