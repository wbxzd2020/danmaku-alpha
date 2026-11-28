ARCHS = arm64
TARGET = iphone:clang:latest:14.0
INSTALL_TARGET_PROCESSES = Player

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = DanmakuAlpha
DanmakuAlpha_FILES = Tweak.x
DanmakuAlpha_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-function
DanmakuAlpha_FRAMEWORKS = UIKit Foundation QuartzCore

include $(THEOS_MAKE_PATH)/tweak.mk
