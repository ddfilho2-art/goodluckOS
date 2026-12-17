# Local libretro-super overrides for the cross-built Cortex-A7 / ARMv7 target.
# libretro-config.sh sources this file from the libretro-super work directory.
export CORTEX_A7=1
export ARM_NEON=1
export ARM_HARDFLOAT=1

# Current upstream DOSBox libretro source stores its makefile in libretro/Makefile.
# libretro-build-common.sh reads the *_build_makefile and *_build_subdir variables.
libretro_dosbox_build_subdir="libretro"
libretro_dosbox_build_makefile="Makefile"
