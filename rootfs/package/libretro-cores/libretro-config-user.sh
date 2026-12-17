# libretro-super target selection for the GoodLuckOS Allwinner A33.
# Force the ARMv7 Linux target even though libretro-super is cross-built on x86_64.
# Its Makefiles use the "armv" token to select ELF .so output and ARMv7 flags.
export ARCH=armv7l
export platform=linux-armv7-neon

# Keep the target tuple from libretro-config.sh as
# unix-armv7-hardfloat-neon. Do not append a second -neon/-hardfloat suffix
# in libretro-build-common.sh.
unset ARM_NEON
unset ARM_HARDFLOAT
unset ARM_SOFTFLOAT
unset CORTEX_A8
unset CORTEX_A9

# Kept as metadata for cores that understand the explicit Cortex-A7 switch.
export CORTEX_A7=1
