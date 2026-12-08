# Experimental branch: Mesa softpipe / Buildroot 2026.11

This branch is based on the pinned upstream snapshot from CodeZombie/goodluckOS, mirrored in this repository as `upstream/main`.

## Changes in this branch

- Buildroot container tag changed from `2026.08-rc2` to `2026.11`.
- Gallium Lima remains enabled for the Mali-400 GPU.
- Gallium softpipe is added as an experimental software renderer option.
- A GitHub Actions workflow builds the rootfs only.

## Purpose

The first experiment checks whether the current goodluckOS rootfs builds with Buildroot 2026.11 and Mesa 26.2.8 while retaining Lima and compiling softpipe as an additional Gallium driver.

## Important limitations

- This does not make Mali-400 hardware support GLES 3.x.
- Softpipe renders on the CPU. It may be too slow for games on the A33 Cortex-A7.
- Enabling softpipe at build time does not prove that a given app can select it at runtime. Driver selection must be tested on the console.
- No kernel change, overclock, microSD swap, or USB/MTP fix is included in this branch.
- CI creates a rootfs artifact only; it does not create a complete flashable image.
- Do not flash the CI artifact to the user's only/original card.

## Validation sequence

1. Confirm Buildroot 2026.11 and Mesa compile successfully.
2. Inspect the resulting config to verify Lima and softpipe are both enabled.
3. Test the rootfs on a spare card / test installation only.
4. Confirm the actual renderer and GLES capabilities at runtime; do not infer them from version-override environment variables.
5. Compare frame rate, frame pacing, memory use, thermals, and stability against the unmodified Lima configuration.
6. Keep Lima as the default unless softpipe demonstrates a specific compatibility benefit without unacceptable performance cost.
