# Perch — keep any window perched above your other apps.
#
#   make test      unit tests
#   make app       build .build/local/Perch.app
#   make run       build it and launch in the background
#   make storm-test  exercise resize and retry decisions without a GUI
#   make storm-live  wait for the user to start a live resize test
#   make install   build it and copy it to /Applications
#   make clean     remove the built apps
#
#   make mas-test  unit tests of the Mac App Store build (PERCH_MAS=1)
#   make mas-app   build .build/mas/Perch.app, sandboxed, to try locally
#   make mas-run   build it and launch in the background
#   make mas-install  build it and copy it to /Applications/Perch-MAS.app
#   make mas-pkg   build the signed installer package for App Store Connect
#                  (see docs/app-store.md)
#
# Needs nothing beyond the Xcode 26 command line tools (Swift 6.2) or later.

BUNDLE_NAME      := Perch
PRODUCT_NAME     := Perch.app
BUNDLE_ID        := tech.sugarhouse.Perch
SPM_PRODUCT      := Perch
ENTITLEMENTS     := Perch.entitlements

# Personal settings (signing identity, bundle ID), kept out of the repo.
-include local.mk

.DEFAULT_GOAL := app

LOCAL_APP        := .build/local/$(PRODUCT_NAME)
LOCAL_BUNDLE_ID  ?= $(BUNDLE_ID)
# "-" signs ad hoc. Set a Developer ID ("Developer ID Application: …") to sign
# with the hardened runtime and a secure timestamp; a stable signature also
# keeps Accessibility and Screen Recording granted across rebuilds.
LOCAL_SIGN_ID    ?= -
ifeq ($(LOCAL_SIGN_ID),-)
LOCAL_SIGN_FLAGS :=
else
LOCAL_SIGN_FLAGS := --options runtime --timestamp
endif
# /Applications, not ~/Applications: on macOS 26 and later, menu bar managers
# such as Bartender do not see the menu bar items of apps run from elsewhere.
INSTALL_DIR      ?= /Applications
LSREGISTER       := /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
PLISTBUDDY       := /usr/libexec/PlistBuddy
SIGNATURE_APP_A  ?= $(LOCAL_APP)
SIGNATURE_APP_B  ?= $(INSTALL_DIR)/$(PRODUCT_NAME)

.PHONY: app install run test test-all release-check clean mas-test mas-check mas-app mas-run mas-install mas-pkg signature-check

.PHONY: storm-test storm-live launch-installed mas-launch-installed

storm-test:
	swift test --jobs 4 --filter 'PreviousInsetTests|BadgeSchedule|FocusedPromptTests|LookedSlotTests'

storm-live:
	mkdir -p .build
	swiftc -swift-version 6 -parse-as-library scripts/Storm.swift -o .build/perch-storm
	.build/perch-storm

# Unit tests: the logic, with no windows, permissions or screen capture.
test:
	swift test

app:
	swift build -c release --product $(SPM_PRODUCT) && \
	BIN="$$(swift build -c release --show-bin-path)/$(SPM_PRODUCT)" && \
	rm -rf "$(LOCAL_APP)" && \
	mkdir -p "$(LOCAL_APP)/Contents/MacOS" "$(LOCAL_APP)/Contents/Resources" && \
	cp "$$BIN" "$(LOCAL_APP)/Contents/MacOS/$(BUNDLE_NAME)" && \
	cp -R Resources/ "$(LOCAL_APP)/Contents/Resources/" && \
	cp Info.plist "$(LOCAL_APP)/Contents/Info.plist" && \
	$(PLISTBUDDY) -c "Set :CFBundleIdentifier $(LOCAL_BUNDLE_ID)" "$(LOCAL_APP)/Contents/Info.plist" && \
	codesign --force --sign "$(LOCAL_SIGN_ID)" $(LOCAL_SIGN_FLAGS) --entitlements $(ENTITLEMENTS) "$(LOCAL_APP)" && \
	codesign --verify --strict "$(LOCAL_APP)" && \
	echo "Built $(LOCAL_APP)"

signature-check:
	@scripts/check-designated-requirements.sh "$(SIGNATURE_APP_A)" "$(SIGNATURE_APP_B)"

install: app
	@scripts/check-designated-requirements.sh --allow-missing "$(LOCAL_APP)" "$(INSTALL_DIR)/$(PRODUCT_NAME)"
	mkdir -p "$(INSTALL_DIR)" && \
	rm -rf "$(INSTALL_DIR)/$(PRODUCT_NAME)" && \
	ditto "$(LOCAL_APP)" "$(INSTALL_DIR)/$(PRODUCT_NAME)" && \
	( $(LSREGISTER) -u "$(CURDIR)/$(LOCAL_APP)" >/dev/null 2>&1 || true ) && \
	echo "Installed $(INSTALL_DIR)/$(PRODUCT_NAME)"

# `install` leaves only the installed copy known to Launch Services; a second
# registered copy of the app in the build folder confuses System Settings'
# permission lists.
#
# A reopen can bring up Settings even when launched in the background.
run: app
	sh scripts/launch-background.sh "$(CURDIR)/$(LOCAL_APP)" --restart-local

launch-installed:
	sh scripts/launch-background.sh "$(INSTALL_DIR)/$(PRODUCT_NAME)"

clean:
	rm -rf .build/local .build/mas

# ---------------------------------------------------------------------------
# Mac App Store build. PERCH_MAS=1 compiles the sandboxed variant: no
# Accessibility, no private API, a Carbon hotkey, Screen Recording only. It
# builds in its own scratch folder so switching flavours does not rebuild the
# other one from scratch, and for both Apple silicon and Intel.

MAS_SCRATCH      := .build/mas-spm
MAS_APP          := .build/mas/$(PRODUCT_NAME)
# The local build is named apart too, so System Settings lists it as itself.
MAS_LOCAL_NAME   := Perch-MAS
MAS_LOCAL_APP    := .build/mas/$(MAS_LOCAL_NAME).app
MAS_PKG          := .build/mas/Perch.pkg
MAS_ENTITLEMENTS := Perch-MAS.entitlements
MAS_BUILD        := PERCH_MAS=1 swift build -c release --product $(SPM_PRODUCT) --scratch-path $(MAS_SCRATCH) --arch arm64 --arch x86_64
# The local build has an identifier of its own, so its sandbox container and
# its Screen Recording grant stay apart from an installed copy of Perch.
MAS_LOCAL_BUNDLE_ID ?= $(BUNDLE_ID).sandboxed
# For the store: the identifier registered in App Store Connect, the team, an
# "Apple Distribution" identity, a "3rd Party Mac Developer Installer" (or
# "Mac Installer Distribution") identity, and the Mac App Store provisioning
# profile. Set them in local.mk.
MAS_BUNDLE_ID    ?= $(BUNDLE_ID)
MAS_TEAM_ID      ?=
MAS_APP_SIGN_ID  ?=
MAS_PKG_SIGN_ID  ?=
MAS_PROFILE      ?=
# A keychain to sign from instead of the default search list (perch-operations
# passes the shared build keychain).
MAS_KEYCHAIN     ?=
MAS_KEYCHAIN_FLAG = $(if $(MAS_KEYCHAIN),--keychain "$(MAS_KEYCHAIN)")
# Every upload needs a larger build number than the last. The commit count only
# grows on main, as for the direct download.
MAS_BUILD_NUMBER ?= $(shell git rev-list --count HEAD)

mas-test:
	PERCH_MAS=1 swift test --scratch-path $(MAS_SCRATCH)

# All three builds (see Sources/Edition.swift), each with its own build folder
# so none rebuilds another's.
test-all: test mas-test
	PERCH_DIRECT=1 swift test --scratch-path .build/direct-spm

# Assemble a bundle, refusing a binary that links the private window-number
# call: $(1) is the bundle identifier, $(2) the bundle's path, $(3) its name.
define mas_bundle
	$(MAS_BUILD) && \
	BIN="$$($(MAS_BUILD) --show-bin-path)/$(SPM_PRODUCT)" && \
	if nm -u "$$BIN" | grep -q '_AXUIElementGetWindow'; then echo "error: private API in the store build" >&2; exit 1; fi && \
	rm -rf "$(2)" && \
	mkdir -p "$(2)/Contents/MacOS" "$(2)/Contents/Resources" && \
	cp "$$BIN" "$(2)/Contents/MacOS/$(BUNDLE_NAME)" && \
	cp -R Resources/ "$(2)/Contents/Resources/" && \
	cp PrivacyInfo.xcprivacy "$(2)/Contents/Resources/" && \
	cp Info.plist "$(2)/Contents/Info.plist" && \
	$(PLISTBUDDY) -c "Set :CFBundleIdentifier $(1)" \
		-c "Set :CFBundleName $(3)" -c "Set :CFBundleDisplayName $(3)" \
		-c "Set :CFBundleVersion $(MAS_BUILD_NUMBER)" \
		-c "Add :LSApplicationCategoryType string public.app-category.productivity" \
		-c "Add :ITSAppUsesNonExemptEncryption bool false" \
		-c "Add :NSHumanReadableCopyright string Copyright © Sugarhouse Tech LLC" \
		"$(2)/Contents/Info.plist"
endef

# A sandboxed app's Screen Recording grant is tied to its signature, and an
# ad hoc one changes with every build, so the grant would never stick.
mas-app:
	@test "$(LOCAL_SIGN_ID)" != "-" || \
		{ echo "error: set LOCAL_SIGN_ID to a Developer ID in local.mk (in a worktree: ln -s ../perch/local.mk local.mk)" >&2; exit 1; }
	$(call mas_bundle,$(MAS_LOCAL_BUNDLE_ID),$(MAS_LOCAL_APP),$(MAS_LOCAL_NAME)) && \
	codesign --force --sign "$(LOCAL_SIGN_ID)" $(LOCAL_SIGN_FLAGS) --entitlements $(MAS_ENTITLEMENTS) "$(MAS_LOCAL_APP)" && \
	codesign --verify --strict "$(MAS_LOCAL_APP)" && \
	codesign -d --entitlements - "$(MAS_LOCAL_APP)" 2>/dev/null | grep -q app-sandbox && \
	echo "Built $(MAS_LOCAL_APP) (sandboxed, $(MAS_LOCAL_BUNDLE_ID))"

# The store's own bundle, signed ad hoc: proves the store build assembles,
# leaves out the private call and is sandboxed, with no store identities.
mas-check:
	$(call mas_bundle,$(MAS_BUNDLE_ID),$(MAS_APP),$(BUNDLE_NAME)) && \
	codesign --force --sign - --entitlements $(MAS_ENTITLEMENTS) "$(MAS_APP)" && \
	codesign --verify --strict "$(MAS_APP)" && \
	codesign -d --entitlements - "$(MAS_APP)" 2>/dev/null | grep -q app-sandbox && \
	echo "Store build checks out: $(MAS_APP)"

# What a release of any build must pass: all three test suites, and the
# store build assembled. perch-operations runs it before every release.
release-check: test-all mas-check

mas-run: mas-app
	sh scripts/launch-background.sh "$(CURDIR)/$(MAS_LOCAL_APP)" --restart-local

mas-launch-installed:
	sh scripts/launch-background.sh "$(INSTALL_DIR)/$(MAS_LOCAL_NAME).app"

# Installed like the full app, and the build folder's copy unregistered, so
# Spotlight and System Settings know only the one in /Applications.
mas-install: mas-app
	@scripts/check-designated-requirements.sh --allow-missing "$(MAS_LOCAL_APP)" "$(INSTALL_DIR)/$(MAS_LOCAL_NAME).app"
	pkill -fx "$(INSTALL_DIR)/$(MAS_LOCAL_NAME)\.app/Contents/MacOS/$(BUNDLE_NAME)" && sleep 1 || true; \
	rm -rf "$(INSTALL_DIR)/$(MAS_LOCAL_NAME).app" && \
	ditto "$(MAS_LOCAL_APP)" "$(INSTALL_DIR)/$(MAS_LOCAL_NAME).app" && \
	( $(LSREGISTER) -u "$(CURDIR)/$(MAS_LOCAL_APP)" >/dev/null 2>&1 || true ) && \
	echo "Installed $(INSTALL_DIR)/$(MAS_LOCAL_NAME).app"

# The store signs with the distribution identity and the profile's
# identifiers; the sandbox is required, the hardened runtime is not.
# Everything in the app must be readable by every user once installed, or
# the store refuses the package (error 90255).
mas-pkg:
	@test -n "$(MAS_TEAM_ID)" -a -n "$(MAS_APP_SIGN_ID)" -a -n "$(MAS_PKG_SIGN_ID)" -a -f "$(MAS_PROFILE)" || \
		{ echo "Set MAS_TEAM_ID, MAS_APP_SIGN_ID, MAS_PKG_SIGN_ID and MAS_PROFILE (see docs/app-store.md)" >&2; exit 1; }
	$(call mas_bundle,$(MAS_BUNDLE_ID),$(MAS_APP),$(BUNDLE_NAME)) && \
	install -m 644 "$(MAS_PROFILE)" "$(MAS_APP)/Contents/embedded.provisionprofile" && \
	ENT=".build/mas/Perch-store.entitlements" && \
	cp $(MAS_ENTITLEMENTS) "$$ENT" && \
	$(PLISTBUDDY) -c "Add :com.apple.application-identifier string $(MAS_TEAM_ID).$(MAS_BUNDLE_ID)" \
		-c "Add :com.apple.developer.team-identifier string $(MAS_TEAM_ID)" "$$ENT" && \
	codesign --force --sign "$(MAS_APP_SIGN_ID)" $(MAS_KEYCHAIN_FLAG) --timestamp --entitlements "$$ENT" "$(MAS_APP)" && \
	codesign --verify --strict "$(MAS_APP)" && \
	chmod -R a+rX "$(MAS_APP)" && \
	productbuild --component "$(MAS_APP)" /Applications --sign "$(MAS_PKG_SIGN_ID)" $(MAS_KEYCHAIN_FLAG) "$(MAS_PKG)" && \
	pkgutil --check-signature "$(MAS_PKG)" >/dev/null && \
	echo "Built $(MAS_PKG)"

