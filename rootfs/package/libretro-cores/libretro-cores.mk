################################################################################
#
# libretro-cores
#
################################################################################

LIBRETRO_CORES_VERSION = 93f0b2ea66d1a1ea335c18d6009245958cc3e4a0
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
	pcsx_rearmed \
	gambatte

LIBRETRO_OPTIONAL_CORES_LIST = \
	nestopia \
	snes9x2005_plus \
	snes9x2010 \
	blastem \
	sameboy \
	gearboy \
	gearsystem \
	gpsp \
	fbneo \
	mame2003_plus \
	neocd \
	mednafen_pce_fast \
	prosystem \
	stella2023 \
	handy \
	gearcoleco \
	fuse \
	bluemsx \
	fmsx \
	vice_x64 \
	cap32 \
	dosbox \
	dosbox_pure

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
	cd $(@D) && ./libretro-fetch.sh $(LIBRETRO_OPTIONAL_CORES_LIST)
	cd $(@D) && ./libretro-fetch.sh $(CMAKE_LIBRETRO_CORES_LIST)
	sh "$(BR2_EXTERNAL_GOODLUCKOS_PATH)/package/libretro-cores/prepare-dosbox-source.sh" "$(@D)/libretro-dosbox" "$(LIBRETRO_DOSBOX_COMMIT)"
endef
LIBRETRO_CORES_POST_EXTRACT_HOOKS += LIBRETRO_CORES_RUN_FETCH

define LIBRETRO_CORES_BUILD_CMDS
	cd $(@D) && \
		CC="$(TARGET_CC)" CXX="$(TARGET_CXX)" CXX11="$(TARGET_CXX)" CXX17="$(TARGET_CXX)" \
		STRIP="$(TARGET_CROSS)strip" \
		AR="$(TARGET_AR)" CFLAGS="$(TARGET_CFLAGS)" CXXFLAGS="$(TARGET_CXXFLAGS) -D_ESFMU_DISABLE_ASM_OPTIMIZATIONS" \
		LDFLAGS="$(TARGET_LDFLAGS)" MAKE="$(MAKE)" \
		./libretro-build.sh $(LIBRETRO_MAJOR_CORES_LIST)

	# Optional cores do not block the baseline. Missing outputs are recorded.
	cd $(@D) && \
		CC="$(TARGET_CC)" CXX="$(TARGET_CXX)" CXX11="$(TARGET_CXX)" CXX17="$(TARGET_CXX)" \
		STRIP="$(TARGET_STRIP)" \
		AR="$(TARGET_AR)" CFLAGS="$(TARGET_CFLAGS)" CXXFLAGS="$(TARGET_CXXFLAGS) -D_ESFMU_DISABLE_ASM_OPTIMIZATIONS" \
		LDFLAGS="$(TARGET_LDFLAGS)" MAKE="$(MAKE)" \
		./libretro-build.sh $(LIBRETRO_OPTIONAL_CORES_LIST) || true

	rm -rf $(@D)/libretro-mgba/build
	mkdir -p $(@D)/libretro-mgba/build
	cd $(@D)/libretro-mgba/build && \
		$(HOST_DIR)/bin/cmake .. \
			-DCMAKE_TOOLCHAIN_FILE=$(HOST_DIR)/share/buildroot/toolchainfile.cmake \
			-DCMAKE_BUILD_TYPE=Release \
			-DBUILD_LIBRETRO=ON -DBUILD_SDL=OFF -DBUILD_QT=OFF \
			-DUSE_FFMPEG=OFF -DUSE_SQLITE3=OFF -DUSE_MINIZIP=OFF \
			-DUSE_EDITLINE=OFF -DUSE_DISCORD_RPC=OFF
	$(MAKE) -C $(@D)/libretro-mgba/build mgba_libretro

	mkdir -p $(@D)/dist/unix
	cp $(@D)/libretro-mgba/build/mgba_libretro.so $(@D)/dist/unix/mgba_libretro.so

	sh "$(BR2_EXTERNAL_GOODLUCKOS_PATH)/package/libretro-cores/check-libretro-cores.sh" "$(@D)/dist/unix" "$(TARGET_CROSS)readelf" $(LIBRETRO_REQUIRED_CORES)

	@set -eu; \
	manifest="$(@D)/source-revisions.tsv"; \
	printf 'source_directory\tgit_commit\n' > "$$manifest"; \
	printf 'libretro-super\t%s\n' "$$(git -C $(@D) rev-parse HEAD)" >> "$$manifest"; \
	for source in $(@D)/libretro-*; do \
		if [ -d "$$source/.git" ]; then \
			printf '%s\t%s\n' "$$(basename "$$source")" "$$(git -C "$$source" rev-parse HEAD)"; \
		fi; \
	done | sort >> "$$manifest"; \
	status="$(@D)/optional-core-status.tsv"; \
	printf 'core_id\tbuild_status\tartifact\n' > "$$status"; \
	for core in $(LIBRETRO_OPTIONAL_CORES_LIST); do \
		artifact="$(@D)/dist/unix/$$core"_libretro.so; \
		if [ -s "$artifact" ] && readelf -h "$artifact" | grep -q 'Class:.*ELF32' && readelf -h "$artifact" | grep -q 'Machine:.*ARM'; then \
			printf '%s\tBUILT\t%s\n' "$core" "$core"_libretro.so >> "$status"; \
		elif [ -s "$artifact" ]; then \
			rm -f "$artifact"; \
			printf '%s\tINVALID_ELF_REMOVED\t-\n' "$core" >> "$status"; \
		else \
			printf '%s\tNOT_EMITTED\t-\n' "$core" >> "$status"; \
		fi; \
	done
endef

define LIBRETRO_CORES_INSTALL_TARGET_CMDS
	$(INSTALL) -d $(TARGET_DIR)/usr/lib/libretro
	$(INSTALL) -m 0755 $(@D)/dist/unix/fceumm_libretro.so $(TARGET_DIR)/usr/lib/libretro/
	$(INSTALL) -m 0755 $(@D)/dist/unix/snes9x2005_libretro.so $(TARGET_DIR)/usr/lib/libretro/
	$(INSTALL) -m 0755 $(@D)/dist/unix/genesis_plus_gx_libretro.so $(TARGET_DIR)/usr/lib/libretro/
	$(INSTALL) -m 0755 $(@D)/dist/unix/quicknes_libretro.so $(TARGET_DIR)/usr/lib/libretro/
	$(INSTALL) -m 0755 $(@D)/dist/unix/dosbox_libretro.so $(TARGET_DIR)/usr/lib/libretro/
	$(INSTALL) -m 0755 $(@D)/dist/unix/pcsx_rearmed_libretro.so $(TARGET_DIR)/usr/lib/libretro/
	$(INSTALL) -m 0755 $(@D)/dist/unix/gambatte_libretro.so $(TARGET_DIR)/usr/lib/libretro/
	$(INSTALL) -m 0755 $(@D)/dist/unix/mgba_libretro.so $(TARGET_DIR)/usr/lib/libretro/
	for core in $(LIBRETRO_OPTIONAL_CORES_LIST); do \
		artifact="$(@D)/dist/unix/$$core"_libretro.so; \
		if [ -s "$$artifact" ]; then \
			$(INSTALL) -m 0755 "$$artifact" $(TARGET_DIR)/usr/lib/libretro/; \
		fi; \
	done
	$(INSTALL) -d $(TARGET_DIR)/usr/share/ga36-core-catalog
	$(INSTALL) -m 0644 $(@D)/source-revisions.tsv $(TARGET_DIR)/usr/share/ga36-core-catalog/
	$(INSTALL) -m 0644 $(@D)/optional-core-status.tsv $(TARGET_DIR)/usr/share/ga36-core-catalog/
endef

$(eval $(generic-package))
