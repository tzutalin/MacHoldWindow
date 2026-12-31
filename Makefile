# HoldWindow: run `make help` for the targets.
.DEFAULT_GOAL := help
VERSION := $(shell /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
SITE := https://tzutalin.github.io/MacHoldWindow/

help: ## List targets
	@awk 'BEGIN {FS = ":.*## "} /^[a-z-]+:.*## / {printf "  %-18s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

setup: ## Install build tools (xcodegen) via Homebrew
	@command -v xcodegen >/dev/null || brew install xcodegen

build: ## Debug build with SwiftPM
	swift build

test: ## Run the HoldWindowCore unit tests
	swift test

strings: ## Check app translations and App Store text limits
	scripts/check-strings.py
	scripts/check-store-locales.py

lint: ## Check formatting with swift-format (advisory)
	swift format lint --recursive Sources Tests

format: ## Format sources in place with swift-format
	swift format --in-place --recursive Sources Tests

dev: build ## Build and run the debug binary with one frame open
	.build/debug/HoldWindow --new-frame

app: ## Release build to build/HoldWindow.app (SIGN_IDENTITY, unsandboxed, local use)
	scripts/bundle.sh

install: ## Bundle, copy to /Applications and relaunch
	scripts/install.sh

archive: setup ## Xcode archive: App Store pkg + Developer ID app
	scripts/archive.sh

dmg: ## Notarized, stapled dist/HoldWindow-$(VERSION).dmg (needs `make archive`)
	scripts/dmg.sh

package: archive dmg ## archive + dmg

check-private-api: ## Fail if the release binary references private Apple APIs
	scripts/check-private-api.sh build/export-devid/HoldWindow.app

upload-mas: ## Upload the App Store pkg (needs ASC_APP_ID and APP_PASSWORD)
	scripts/upload-mas.sh

site: ## Serve the GitHub Pages site (docs/) at http://localhost:8000
	cd docs && python3 -m http.server 8000

site-check: ## Check the published site pages return 200
	@for p in "" privacy.html support.html; do \
	  code=$$(curl -s -o /dev/null -w '%{http_code}' "$(SITE)$$p"); \
	  echo "$$code $(SITE)$$p"; [ "$$code" = 200 ] || exit 1; done

release: test package ## Test, archive, build the DMG; publishing is in RELEASE_SOP.md
	@echo "Built $(VERSION). Next steps: RELEASE_SOP.md (GitHub release, make upload-mas)."

clean: ## Remove build outputs
	rm -rf .build build dist packaging/HoldWindow.xcodeproj

.PHONY: help setup build test lint format dev app install archive dmg package check-private-api upload-mas site site-check release clean
