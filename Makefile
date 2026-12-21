NAME := TrackpadThumbstick
APP := build/$(NAME).app
CONTENTS := $(APP)/Contents
BINARY := $(CONTENTS)/MacOS/$(NAME)
SWIFTFLAGS := -swift-version 5 -target $(shell uname -m)-apple-macos13.0 -parse-as-library
SIGN_IDENTITY ?= -
INSTALL_DIR ?= /Applications

.PHONY: all test run install icon
all: $(BINARY)

$(BINARY): Sources/*.swift Resources/Info.plist Resources/AppIcon.icns Makefile
	mkdir -p "$(CONTENTS)/MacOS" "$(CONTENTS)/Resources"
	cp Resources/Info.plist "$(CONTENTS)/Info.plist"
	cp Resources/AppIcon.icns "$(CONTENTS)/Resources/"
	swiftc $(SWIFTFLAGS) -O Sources/*.swift -o "$@"
	codesign --force --sign "$(SIGN_IDENTITY)" "$(APP)"
	codesign --verify --strict "$(APP)"

test:
	mkdir -p build
	swiftc $(SWIFTFLAGS) -warnings-as-errors Sources/Stick.swift Sources/Keyboard.swift Sources/Trackpad.swift Sources/Pointer.swift Tests/*.swift -o build/tests
	build/tests

install: all
	mkdir -p "$(INSTALL_DIR)"
	ditto "$(APP)" "$(INSTALL_DIR)/$(NAME).app"
	codesign --verify --strict "$(INSTALL_DIR)/$(NAME).app"

run: all
	open "$(APP)"

icon:
	swift Scripts/Icon.swift
