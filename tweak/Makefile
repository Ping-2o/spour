TARGET := iphone:clang:latest:16.0
ARCHS := arm64
FINALPACKAGE := 1

SG_VERSION := $(or $(shell cat ../version.txt 2>/dev/null),0.0.0)
PACKAGE_VERSION := $(SG_VERSION)

include $(THEOS)/makefiles/common.mk

TWEAK_NAME := spotifyglass

spotifyglass_FILES := $(shell find Sources -name '*.m' -o -name '*.x' -o -name '*.swift' | sort)
spotifyglass_CFLAGS := -fobjc-arc -ISources -DSG_VERSION=\"$(SG_VERSION)\"
spotifyglass_FRAMEWORKS := UIKit QuartzCore UniformTypeIdentifiers MediaPlayer CoreImage AudioToolbox AVFoundation AVKit CoreHaptics Accelerate Network CoreML Metal ShazamKit CoreVideo JavaScriptCore CoreText WebKit Security MetricKit AuthenticationServices
spotifyglass_LIBRARIES := z sqlite3

spotifyglass_LOGOS_DEFAULT_GENERATOR := internal

# The tweak's data files travel in spotifyglass.bundle, installed at
# /Library/Application Support/spotifyglass: Resources/Chroma/Shaders holds Chroma's Metal sources
# and manifest, which Shared/Shader/SGShaderCatalog reads at runtime.
spotifyglass_BUNDLE_RESOURCE_DIRS := Resources

SG_AUDIO := ../vendor/audio
spotifyglass_OBJ_FILES := $(SG_AUDIO)/build/ios/libsgaudio.a
Sources/Shared/AudioEffects/SGDSPCrossfeed.m_CFLAGS := -isystem $(SG_AUDIO)/libbs2b
Sources/Shared/AudioEffects/SGDSPLiveprog.m_CFLAGS := -isystem $(SG_AUDIO)/wdl/eel2

include $(THEOS_MAKE_PATH)/tweak.mk

spotifyglass.all.tweak.variables: sg-audio
.PHONY: sg-audio
sg-audio:
	@$(MAKE) --no-print-directory -C $(SG_AUDIO) PLATFORM=ios

before-all::
	@if [ -x ../scripts/check-layers.sh ]; then ../scripts/check-layers.sh Sources; fi
