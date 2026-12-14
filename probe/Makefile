TARGET := iphone:clang:latest:15.0
ARCHS = arm64
THEOS_PACKAGE_SCHEME = rootless
INSTALL_TARGET_PROCESSES = CarPlay

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = SplitCarProbe
SplitCarProbe_FILES = Probe.xm
SplitCarProbe_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-function
SplitCarProbe_FRAMEWORKS = UIKit

include $(THEOS_MAKE_PATH)/tweak.mk
