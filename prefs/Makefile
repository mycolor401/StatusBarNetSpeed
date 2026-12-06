TARGET = iphone:clang:latest:15.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = StatusBarNetSpeedPrefs

StatusBarNetSpeedPrefs_FILES = StatusBarNetSpeedRootListController.m
StatusBarNetSpeedPrefs_INSTALL_PATH = /Library/PreferenceBundles
StatusBarNetSpeedPrefs_FRAMEWORKS = UIKit
StatusBarNetSpeedPrefs_PRIVATE_FRAMEWORKS = Preferences
StatusBarNetSpeedPrefs_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/bundle.mk

internal-stage::
	$(ECHO_NOTHING)mkdir -p "$(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences"$(ECHO_END)
	$(ECHO_NOTHING)cp entry.plist "$(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences/StatusBarNetSpeedPrefs.plist"$(ECHO_END)
