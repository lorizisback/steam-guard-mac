APP = .build/Steam Guard Codes.app
BIN = $(APP)/Contents/MacOS/SteamGuardCodes
CORE = Account.swift Backup.swift Vault.swift
SOURCES = $(CORE) CodesApp.swift ImportView.swift
SWIFTC = xcrun swiftc -swift-version 6 -warnings-as-errors -target $(shell uname -m)-apple-macos14.0 -module-cache-path .build/modules

.PHONY: build check
build:
	mkdir -p "$(APP)/Contents/MacOS"
	cp Info.plist "$(APP)/Contents/"
	$(SWIFTC) -O $(SOURCES) -o "$(BIN)"
	codesign --force --sign - --options runtime "$(APP)"

check: build
	plutil -lint Info.plist
	codesign --verify --strict "$(APP)"
	xcrun swift-format lint --strict $(SOURCES) Tests.swift
	$(SWIFTC) $(CORE) Tests.swift -o .build/tests
	.build/tests
