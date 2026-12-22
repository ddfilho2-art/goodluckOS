################################################################################
#
# ga36-control-center
#
################################################################################

GA36_CONTROL_CENTER_SITE = $(GA36_CONTROL_CENTER_PKGDIR)
GA36_CONTROL_CENTER_SITE_METHOD = local
GA36_CONTROL_CENTER_DEPENDENCIES = sdl2 imgui mesa3d gstreamer1 gst1-plugins-base gst1-plugins-good gst1-plugins-bad

GA36_GSTREAMER_CFLAGS = \
	-I$(STAGING_DIR)/usr/include/gstreamer-1.0 \
	-I$(STAGING_DIR)/usr/include/glib-2.0 \
	-I$(STAGING_DIR)/usr/lib/glib-2.0/include

define GA36_CONTROL_CENTER_BUILD_CMDS
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -std=c++11 \
		-I$(STAGING_DIR)/usr/include/SDL2 \
		-o $(@D)/ga36-control-center $(@D)/ga36-control-center.cpp \
		$(TARGET_LDFLAGS) -lpthread -lSDL2 -limgui
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -std=c++11 \
		-I$(STAGING_DIR)/usr/include/SDL2 \
		-o $(@D)/ga36-gpu-benchmark $(@D)/gpu-benchmark.cpp \
		$(TARGET_LDFLAGS) -lSDL2 -lGLESv2 -lEGL
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -std=c++11 \
		-I$(STAGING_DIR)/usr/include/SDL2 $(GA36_GSTREAMER_CFLAGS) \
		-o $(@D)/ga36-video-benchmark $(@D)/video-benchmark.cpp \
		$(TARGET_LDFLAGS) -lpthread -lSDL2 -limgui \
		-lgstapp-1.0 -lgstvideo-1.0 -lgstbase-1.0 -lgstreamer-1.0 \
		-lgobject-2.0 -lglib-2.0
endef

define GA36_CONTROL_CENTER_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/ga36-control-center $(TARGET_DIR)/usr/bin/ga36-control-center
	$(INSTALL) -D -m 0755 $(@D)/ga36-gpu-benchmark $(TARGET_DIR)/usr/bin/ga36-gpu-benchmark
	$(INSTALL) -D -m 0755 $(@D)/ga36-video-benchmark $(TARGET_DIR)/usr/bin/ga36-video-benchmark
endef

$(eval $(generic-package))
