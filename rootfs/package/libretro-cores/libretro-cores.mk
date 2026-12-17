################################################################################
#
# libretro-cores
#
################################################################################

LIBRETRO_CORES_VERSION = origin/master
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
	test -f $(@D)/rules.d/core-rules.sh
	grep -q '^libretro_dosbox_makefile="Makefile.libretro"$$' $(@D)/rules.d/core-rules.sh || { echo "ERROR: upstream DOSBox rule changed; review the required makefile override" >&2; exit 1; }
	awk -v original='libretro_dosbox_makefile="Makefile.libretro"' \
		-v subdir='libretro_dosbox_build_subdir="libretro"' \
		-v makefile='libretro_dosbox_build_makefile="Makefile"' \
		-v platform='libretro_dosbox_build_platform="unix"' \
		'$$0 == original { print subdir; print makefile; print platform; found=1; next } { print } END { if (!found) exit 1 }' \
		$(@D)/rules.d/core-rules.sh > $(@D)/rules.d/core-rules.sh.tmp
	mv $(@D)/rules.d/core-rules.sh.tmp $(@D)/rules.d/core-rules.sh
	grep -q '^libretro_dosbox_build_makefile="Makefile"$' $(@D)/rules.d/core-rules.sh
	grep -q '^libretro_dosbox_build_platform="unix"$' $(@D)/rules.d/core-rules.sh
	cd $(@D) && ./libretro-fetch.sh $(LIBRETRO_MAJOR_CORES_LIST)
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
		CFLAGS="$(TARGET_CFLAGS)" \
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

	@set -eu; for core in $(LIBRETRO_REQUIRED_CORES); do \
		artifact="$(@D)/dist/unix/$${core}_libretro.so"; \
		if [ ! -s "$artifact" ]; then \
			echo "ERROR: required libretro core artifact missing or empty: $artifact" >&2; \
			echo "Build must use platform=linux-armv7-neon so libretro-super emits ARMv7 hard-float .so files." >&2; \
			exit 1; \
		fi; \
	done
endef

define LIBRETRO_CORES_INSTALL_TARGET_CMDS
	$(INSTALL) -d $(TARGET_DIR)/usr/lib/libretro
	for core in $(LIBRETRO_REQUIRED_CORES); do \
		$(INSTALL) -m 0755 $(@D)/dist/unix/$${core}_libretro.so $(TARGET_DIR)/usr/lib/libretro/; \
	done
endef

$(eval $(generic-package))
