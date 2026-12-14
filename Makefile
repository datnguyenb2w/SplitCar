TARGET := iphone:clang:latest:15.0
ARCHS = arm64
THEOS_PACKAGE_SCHEME = rootless
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = SplitCar
SplitCar_FILES = $(wildcard src/*.mm) $(wildcard src/*.c) $(wildcard src/hooks/*.xm)
# SC-036: nhung dung phien ban + commit cua ban build vao header file log
SC_VERSION := $(shell grep '^Version:' control | cut -d' ' -f2)
SC_COMMIT := $(shell git describe --always --dirty --abbrev=12 2>/dev/null || echo unknown)
SplitCar_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-function -DSC_VERSION='"$(SC_VERSION)"' -DSC_COMMIT='"$(SC_COMMIT)"'
SplitCar_FRAMEWORKS = UIKit QuartzCore

include $(THEOS_MAKE_PATH)/tweak.mk
