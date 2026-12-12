TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
THEOS_PACKAGE_SCHEME = rootless
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = SplitCar
SplitCar_FILES = $(wildcard src/*.mm) $(wildcard src/hooks/*.xm)
SplitCar_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-function
SplitCar_FRAMEWORKS = UIKit QuartzCore

include $(THEOS_MAKE_PATH)/tweak.mk
