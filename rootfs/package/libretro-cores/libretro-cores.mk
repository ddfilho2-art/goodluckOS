################################################################################
#
# libretro-cores
#
################################################################################

# Pin the libretro-super ruleset so upstream master movement cannot silently
# change the fetch/build recipe during an otherwise identical Buildroot build.
LIBRETRO_CORES_VERSION = 93f0b2ea66d1a1ea335c18d6009245958cc3e4a0
# Pin the DOSBox-X wrapper repo separately; it contains a required Git submodule.
LIBRETRO_DOSBOX_COMMIT = db9957b5ea85268d7f84c89bf5c596763e184788
LIBRETRO_CORES_SITE = https://github.com/libretro/libretro-super.git
LIBRETRO_CORES_SITE_METHOD = git
LIBRETRO_CORES_LICENSE = Various (GPL-2.0+, MIT, Non-Commercial)
LIBRETRO_CORES_LICENSE_FILES = COPYING

LIBRETRO_CORES_DEPENDENCIES = zlib host-cmake

LIBRETRO_MAJOR_CORES_LIST = \
	fceumm \
	snes9x2005 \
	genesis_plus_gx \
	quicknes \
	dosbox \
	pcsx_rearmed \
	gambatte

CMAKE_LIBRETRO_CORES_LIST = \
	mgba

LIBRETRO_REQUIRED_CORES = \
	fceumm \
	snes9x2005 \
	genesis_plus_gx \
	quicknes \
	dosbox \
	pcsx_rearmed \
	gambatte \
	mgba

define LIBRETRO_CORES_RUN_FETCH
	cp $(BR2_EXTERNAL_GOODLUCKOS_PATH)/package/libretro-cores/libretro-config-user.sh $(@D)/libretro-config-user.sh
	sh "$(BR2_EXTERNAL_GOODLUCKOS_PATH)/package/libretro-cores/patch-dosbox-rule.sh" "$(@D)"
	cd $(@D) && ./libretro-fetch.sh $(LIBRETRO_MAJOR_CORES_LIST)
	sh "$(BR2_EXTERNAL_GOODLUCKOS_PATH)/package/libretro-cores/prepare-dosbox-source.sh" "$(@D)/libretro-dosbox" "$(LIBRETRO_DOSBOX_COMMIT)"
	cd $(@D) && ./libretro-fetch.sh $(CMAKE_LIBRETRO_CORES_LIST)
endef
LIBRETRO_CORES_POST_EXTRACT_HOOKS += LIBRETRO_CORES_RUN_FETCH

define LIBRETRO_CORES_BUILD_CMDS
	cd $(@D) && \
		CC="$(TARGET_CC)" \
		CXX="$(TARGET_CXX)" \
		CXX11="$(TARGET_CXX)" \
		CXX17="$(TARGET_CXX)" \
		AR="$(TARGET_AR)" \
		# DOSBox-X lists esfm.c under SOURCES_C, whose Makefile rule uses CC/CFLAGS.
		# This define selects the existing scalar C fallback on ARMv7; the ESFM
		# synthesis routine remains enabled (only its incompatible inline asm is bypassed).
		CFLAGS="$(TARGET_CFLAGS) -D_ESFMU_DISABLE_ASM_OPTIMIZATIONS" \
		CXXFLAGS="$(TARGET_CXXFLAGS)" \
		LDFLAGS="$(TARGET_LDFLAGS)" \
		MAKE="$(MAKE)" \
		./libretro-build.sh $(LIBRETRO_MAJOR_CORES_LIST)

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

	mkdir -p $(@D)/dist/unix
	cp $(@D)/libretro-mgba/build/mgba_libretro.so $(@D)/dist/unix/mgba_libretro.so
	sh "$(BR2_EXTERNAL_GOODLUCKOS_PATH)/package/libretro-cores/check-libretro-cores.sh" "$(@D)/dist/unix" "$(TARGET_CROSS)readelf" $(LIBRETRO_REQUIRED_CORES)
endef

define LIBRETRO_CORES_INSTALL_TARGET_CMDS
	$(INSTALL) -d $(TARGET_DIR)/usr/lib/libretro
	for core in $(LIBRETRO_REQUIRED_CORES); do \
		$(INSTALL) -m 0755 $(@D)/dist/unix/$$core"_libretro.so" $(TARGET_DIR)/usr/lib/libretro/; \
	done
endef

$(eval $(generic-package))
