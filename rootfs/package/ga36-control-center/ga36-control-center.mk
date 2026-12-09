################################################################################
#
# ga36-control-center
#
################################################################################

GA36_CONTROL_CENTER_SITE = $(GA36_CONTROL_CENTER_PKGDIR)
GA36_CONTROL_CENTER_SITE_METHOD = local
GA36_CONTROL_CENTER_DEPENDENCIES = sdl2 imgui mesa3d

# Main hardware monitor, using the GoodLuckOS SDL2 + Dear ImGui stack.
define GA36_CONTROL_CENTER_BUILD_CMDS
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -std=c++11 \
		-I$(STAGING_DIR)/usr/include/SDL2 \
		-o $(@D)/ga36-control-center $(@D)/ga36-control-center.cpp \
		$(TARGET_LDFLAGS) -lpthread -lSDL2 -limgui
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -std=c++11 \
		-I$(STAGING_DIR)/usr/include/SDL2 \
		-o $(@D)/ga36-gpu-benchmark $(@D)/gpu-benchmark.cpp \
		$(TARGET_LDFLAGS) -lSDL2 -lGLESv2 -lEGL
endef

define GA36_CONTROL_CENTER_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/ga36-control-center $(TARGET_DIR)/usr/bin/ga36-control-center
	$(INSTALL) -D -m 0755 $(@D)/ga36-gpu-benchmark $(TARGET_DIR)/usr/bin/ga36-gpu-benchmark
endef

$(eval $(generic-package))
