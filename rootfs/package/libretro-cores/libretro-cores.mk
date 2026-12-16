################################################################################
#
# libretro-cores
#
################################################################################

# Pin libretro-super to the exact snapshot used by the successful core build
# in Actions run #36; do not silently follow a moving origin/master branch.
LIBRETRO_CORES_VERSION = 9665c82bc4e23a770ffaea3f17efca5d5153530c
LIBRETRO_CORES_SITE = https://github.com/libretro/libretro-super.git
LIBRETRO_CORES_SITE_METHOD = git
LIBRETRO_CORES_LICENSE = Various (GPL-2.0+, MIT, Non-Commercial)
LIBRETRO_CORES_LICENSE_FILES = COPYING

LIBRETRO_CORES_DEPENDENCIES = zlib host-cmake libgles

# These cores are selected for the A33 / Cortex-A7 (ARMv7 + NEON).
LIBRETRO_MAJOR_CORES_LIST = \
	fceumm \
	snes9x2005 \
	genesis_plus_gx \
	quicknes \
	dosbox_pure \
	pcsx_rearmed \
	gambatte \
	mupen64plus_next \
	yabause

define LIBRETRO_CORES_RUN_FETCH
	cd $(@D) && ./libretro-fetch.sh $(LIBRETRO_MAJOR_CORES_LIST)
	cd $(@D) && ./libretro-fetch.sh melonds
	cd $(@D) && ./libretro-fetch.sh mgba
	cd $(@D) && ./libretro-fetch.sh flycast
endef
LIBRETRO_CORES_POST_EXTRACT_HOOKS += LIBRETRO_CORES_RUN_FETCH

define LIBRETRO_CORES_BUILD_CMDS
	# Force the target profile to Linux ARMv7 hard-float + NEON; the build
	# runner itself is x86_64 and must never determine the core architecture.
	# Mupen64Plus-Next must link against the device's OpenGL ES 2 stack,
	# not desktop libGL (the clone uses the Lima/Mali-400 GLES path).
	sed -i 's/^FORCE_GLES ?= 0/FORCE_GLES ?= 1/' $(@D)/libretro-mupen64plus_next/Makefile
	grep -q '^FORCE_GLES ?= 1' $(@D)/libretro-mupen64plus_next/Makefile

	# Cross-build the cores supported by libretro-super's ARMv7 platform.
	cd $(@D) && \
		ARCH=armv7l platform=linux-armv7-neon \
		CC="$(TARGET_CC)" \
		CXX="$(TARGET_CXX)" \
		AR="$(TARGET_AR)" \
		CFLAGS="$(TARGET_CFLAGS)" \
		CXXFLAGS="$(TARGET_CXXFLAGS)" \
		LDFLAGS="$(TARGET_LDFLAGS)" \
		MAKE="$(MAKE)" \
		./libretro-build.sh $(LIBRETRO_MAJOR_CORES_LIST)

	# melonDS's Makefile does not recognize libretro-super's synthetic
	# unix-armv7-hardfloat-neon platform string. It falls through to its
	# Windows/MinGW branch, enables desktop OpenGL and then fails on GL/gl.h.
	# Build melonDS through its Unix ARM32 branch instead: this uses the
	# software 3D renderer and avoids a desktop-GL dependency on the A33.
	$(MAKE) -C $(@D)/libretro-melonds -f Makefile platform=unix ARCH=armv7l clean
	$(MAKE) -C $(@D)/libretro-melonds -f Makefile platform=unix ARCH=armv7l \
		CC="$(TARGET_CC)" \
		CXX="$(TARGET_CXX)" \
		AR="$(TARGET_AR)"
	test -s $(@D)/libretro-melonds/melonds_libretro.so

	rm -rf $(@D)/libretro-mgba/build
	mkdir -p $(@D)/libretro-mgba/build
	cd $(@D)/libretro-mgba/build && \
		$(HOST_DIR)/bin/cmake .. \
			-DCMAKE_TOOLCHAIN_FILE=$(HOST_DIR)/share/buildroot/toolchainfile.cmake \
			-DCMAKE_BUILD_TYPE=Release \
			-DBUILD_LIBRETRO=ON \
			-DBUILD_SDL=OFF \
			-DBUILD_QT=OFF \
			-DUSE_FFMPEG=OFF \
			-DUSE_SQLITE3=OFF \
			-DUSE_MINIZIP=OFF \
			-DUSE_EDITLINE=OFF \
			-DUSE_DISCORD_RPC=OFF
	$(MAKE) -C $(@D)/libretro-mgba/build mgba_libretro

	# Flycast's GLES2 renderer still needs its GL context/symbol layer.
	# USE_GLES2 selects GLES2 sources and headers (not desktop GL); the
	# USE_OPENGL code macro is also required so Renderer_if.cpp has a
	# valid renderer case instead of an empty switch with a dangling default.
	rm -rf $(@D)/libretro-flycast/build
	$(HOST_DIR)/bin/cmake -S $(@D)/libretro-flycast -B $(@D)/libretro-flycast/build \
		-DCMAKE_TOOLCHAIN_FILE=$(HOST_DIR)/share/buildroot/toolchainfile.cmake \
		-DCMAKE_BUILD_TYPE=Release \
		-DCMAKE_POSITION_INDEPENDENT_CODE=ON \
		-DLIBRETRO=ON \
		-DUSE_GLES2=ON \
		-DUSE_GLES=OFF \
		-DUSE_OPENGL=ON \
		-DUSE_VULKAN=OFF \
		-DUSE_OPENMP=OFF \
		-DUSE_HOST_SDL=OFF \
		-DUSE_HOST_LIBZIP=OFF \
		-DUSE_HOST_LIBCHDR=OFF \
		-DUSE_ALSA=OFF \
		-DUSE_LIBAO=OFF \
		-DUSE_OSS=OFF \
		-DUSE_PULSEAUDIO=OFF \
		-DUSE_BREAKPAD=OFF \
		-DUSE_LUA=OFF \
		-DUSE_DISCORD=OFF \
		-DUSE_LIBCDIO=OFF \
		-DENABLE_CTEST=OFF \
		-DTEST_AUTOMATION=OFF \
		-DCMAKE_C_FLAGS="$(TARGET_CFLAGS)" \
		-DCMAKE_CXX_FLAGS="$(TARGET_CXXFLAGS) -DUSE_OPENGL" \
		-DCMAKE_SHARED_LINKER_FLAGS="$(TARGET_LDFLAGS)"
	$(MAKE) -C $(@D)/libretro-flycast/build

	mkdir -p $(@D)/dist/unix
	cp $(@D)/libretro-melonds/melonds_libretro.so $(@D)/dist/unix/melonds_libretro.so
	cp $(@D)/libretro-mgba/build/mgba_libretro.so $(@D)/dist/unix/mgba_libretro.so
	find $(@D)/libretro-flycast/build -type f -name flycast_libretro.so -exec cp -f {} $(@D)/dist/unix/flycast_libretro.so \;

	# Fail if any menu core was not actually produced.
	set -e; for core in \
		fceumm_libretro.so snes9x2005_libretro.so genesis_plus_gx_libretro.so \
		quicknes_libretro.so dosbox_pure_libretro.so pcsx_rearmed_libretro.so \
		gambatte_libretro.so mupen64plus_next_libretro.so melonds_libretro.so \
		yabause_libretro.so mgba_libretro.so flycast_libretro.so; do \
		test -s "$(@D)/dist/unix/$$core" || { echo "ERROR: core not built: $$core"; exit 1; }; \
	done
endef

define LIBRETRO_CORES_INSTALL_TARGET_CMDS
	$(INSTALL) -d $(TARGET_DIR)/usr/lib/libretro
	find $(@D)/dist/unix -name "*_libretro.so" -exec \
		$(INSTALL) -D -m 0755 {} $(TARGET_DIR)/usr/lib/libretro/ \;
endef

$(eval $(generic-package))
