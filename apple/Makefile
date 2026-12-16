# All checks for the native app. GitHub Actions (.github/workflows/ci.yml) runs them on every PR
# and on main, and its required checks gate merging; `make ready` runs them locally for release preflight.

SWIFT_SOURCES := Cauldron CauldronImports CauldronShare CauldronWidgets Shared ShareSheet CauldronTests CauldronUITests CauldronKit/Package.swift CauldronKit/Sources CauldronKit/Tests CauldronKit/Models
## extra xcodebuild arguments; CI sets these to build unsigned
XCODEBUILD_FLAGS ?=
XCODEBUILD := xcodebuild -project Cauldron.xcodeproj -scheme Cauldron -skipPackagePluginValidation $(XCODEBUILD_FLAGS)
IOS_SIMULATOR ?= platform=iOS Simulator,name=iPhone 17,OS=27.0
PLATFORM ?= macos
CONFIGURATION ?= Debug

.PHONY: ready format lint lint-store lint-buttons lint-colors lint-copy lint-project test test-kit test-models test-app test-mac test-ios build project test-focused tooling-test setup-hooks workflow-status release-build release-preflight release-candidate

## the full suite, which release preflight needs; Mac UI automation is opt-in (docs/native/ui-evidence.md)
ready:
	python3 -B ../tools/checks.py ready

## rewrite sources in place
format:
	swift format format --in-place --recursive --parallel $(SWIFT_SOURCES)

## fail on anything `make format` would change, and on lint rules
lint: lint-store lint-buttons lint-colors lint-copy lint-project
	swift format lint --strict --recursive --parallel $(SWIFT_SOURCES)

## Only CauldronStore may open a store. A container made anywhere else can land on
## SwiftData's default file, which an unsandboxed Mac app shares with other apps. Views take
## the app's container as `.modelContainer(container)`.
lint-store:
	python3 -B ../tools/hooks.py lint-native --policy store

## `.borderedProminent` draws its label in the tint inside a Form or List, which is also its
## fill, so the text disappears. Use `.brandProminent` instead.
lint-buttons:
	python3 -B ../tools/hooks.py lint-native --policy buttons

## Bedrock tokens only (AGENTS.md B1): no raw colours, system colours or Palette ramps outside
## Shared/BrandColors.swift.
lint-colors:
	python3 -B ../tools/hooks.py lint-native --policy colors

## SwiftSyntax parses app view expressions so only visible literal copy is caught.
lint-copy:
	python3 -B ../tools/hooks.py lint-native --policy copy

## XcodeGen can leave TEMP_ placeholder IDs in the generated project. For a version bump,
## use `tools/release.py bump`, which edits only the version lines.
lint-project:
	python3 -B ../tools/hooks.py lint-native --policy project

test: test-kit test-app

## CauldronKit only. This is the one that also runs on Linux.
test-kit:
	swift test --package-path CauldronKit

## the tear model of the brew timers (docs/native/tear.md); needs Bun, gets tear from npm. It must
## pass as written and still catch its planted bug, or the model has stopped testing anything.
TEAR := bunx @anomaly/tear@0.3.1
BREW_MODEL := CauldronKit/.build/debug/brew-timer-model
test-models:
	swift build --package-path CauldronKit --product brew-timer-model
	$(TEAR) test --host $(BREW_MODEL) --runs 300
	@out=$$($(TEAR) test --host $(BREW_MODEL) --plant-bug --runs 300 2>&1); status=$$?; \
	if [ $$status -ne 1 ] || ! printf '%s' "$$out" | grep -q 'assert:not-done-early'; then \
	  printf '%s\n' "$$out"; echo "test-models: the brew model no longer catches its planted bug"; exit 1; \
	fi; echo "test-models: the brew model caught its planted bug (not-done-early)"

test-app: test-mac test-ios

## refuses to start on a locked screen, where the host-app runner hangs at shield(2001); it checks
## again after the build, since the screen can lock during the minutes the compile takes
test-mac:
	python3 -B ../tools/checks.py screen-lock
	$(XCODEBUILD) -destination "platform=macOS" build-for-testing
	python3 -B ../tools/checks.py screen-lock
	$(XCODEBUILD) -destination "platform=macOS" test-without-building

test-ios:
	$(XCODEBUILD) -destination "$(IOS_SIMULATOR)" test

## build the app for both platforms without running tests
build:
	$(XCODEBUILD) -destination "platform=macOS" build
	$(XCODEBUILD) -destination "$(IOS_SIMULATOR)" build

## regenerate Cauldron.xcodeproj after editing project.yml
project:
	xcodegen generate --spec project.yml

## a focused app suite/method; method selectors include parentheses
test-focused:
	python3 -B ../tools/checks.py focused --platform "$(PLATFORM)" --test "$(TEST)"

tooling-test:
	python3 -B -m unittest discover -s ../tools/tests -v

setup-hooks:
	python3 -B ../tools/hooks.py install

workflow-status:
	python3 -B ../tools/workflow.py status

## build signed artifacts without launching the app or initializing CloudKit
release-build:
	python3 -B ../tools/release.py build --configuration "$(CONFIGURATION)"

## read-only release gate; this target neither tags nor pushes. DEBUG_APP and RELEASE_APP are
## optional: without them it picks the newest Debug and Release builds of HEAD that still verify.
release-preflight:
	python3 -B ../tools/release.py preflight "$(VERSION)" $(if $(DEBUG_APP),--debug-app "$(DEBUG_APP)") $(if $(RELEASE_APP),--release-app "$(RELEASE_APP)")

## the whole release candidate for VERSION=vX.Y.Z on the clean HEAD, stopping at the first failure:
## the plan gate (version, clean tree, schema evidence) before anything slow, then the full suite,
## both signed builds and preflight. It prints the tag commands but never tags or pushes.
release-candidate:
	@test -n "$(VERSION)" || { echo "release-candidate: set VERSION=vX.Y.Z"; exit 2; }
	python3 -B ../tools/release.py plan "$(VERSION)" --gate
	$(MAKE) ready
	python3 -B ../tools/release.py build --configuration Debug
	python3 -B ../tools/release.py build --configuration Release
	python3 -B ../tools/release.py preflight "$(VERSION)"
