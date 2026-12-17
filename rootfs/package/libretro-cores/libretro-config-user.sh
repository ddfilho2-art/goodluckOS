# Local libretro-super overrides for the cross-built Cortex-A7 / ARMv7 target.
# libretro-config.sh sources this file from the libretro-super work directory.
export CORTEX_A7=1
export ARM_NEON=1
export ARM_HARDFLOAT=1

# Current upstream DOSBox libretro source stores its build makefile in libretro/Makefile.
# The generic libretro-super rule still points at the removed Makefile.libretro path.
libretro_dosbox_build_subdir="libretro"
libretro_dosbox_makefile="Makefile"
