THEOS ?= /var/mobile/theos

TARGET = iphone:clang:latest:15.0
ARCHS = arm64 arm64e

INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = StatusBarNetSpeed

StatusBarNetSpeed_FILES = Tweak.x
StatusBarNetSpeed_CFLAGS = -fobjc-arc -Wno-undeclared-selector -Wno-deprecated-declarations
StatusBarNetSpeed_FRAMEWORKS = Foundation UIKit

SUBPROJECTS = prefs

include $(THEOS_MAKE_PATH)/tweak.mk
include $(THEOS_MAKE_PATH)/aggregate.mk
