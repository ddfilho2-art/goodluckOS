################################################################################
#
# fatresize
#
################################################################################

FATRESIZE_VERSION = 75cbc388dc7fc6add789812a3f7ddaead2d44379
FATRESIZE_SITE = https://github.com/ya-mouse/fatresize.git
FATRESIZE_SITE_METHOD = git
FATRESIZE_DEPENDENCIES = host-pkgconf parted
FATRESIZE_LICENSE = GPL-3.0+
FATRESIZE_LICENSE_FILES = COPYING

$(eval $(autotools-package))
