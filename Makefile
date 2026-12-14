# ---------- fvm / flutter resolution ----------
# Prefer fvm when present (any of: PATH, standalone path, common install dirs),
# otherwise fall back to a system `flutter` on PATH.
FVM_STANDALONE := $(HOME)/fvm/bin/fvm
GET_FVM = $(shell command -v fvm 2>/dev/null || \
	for p in "$(FVM_STANDALONE)" "$(HOME)/.local/bin/fvm" "$(HOME)/.pub-cache/bin/fvm"; do \
		[ -x "$$p" ] && echo "$$p" && break; \
	done)
# Recursive (=) so the value is resolved when each recipe runs — after
# ensure-fvm may have just installed fvm on a bare CI container.
FLUTTER = $(GET_FVM) flutter
DART    = $(GET_FVM) dart


# Release versioning: pubspec supplies the semver, BUILD_NUM is the per-build
# suffix (also passed to Flutter so build/web/version.json carries it).
BUILD_NUM := $(shell date +%s)
APP_VERSION := $(shell sed -n 's/^version:[[:space:]]*//p' pubspec.yaml | head -1 | cut -d+ -f1)
RELEASE_TAG ?= v$(APP_VERSION)-$(BUILD_NUM)
DIST_DIR := dist
RELEASE_REPO = flrnsbt/snap_wake

DART_DEFINES = --dart-define-from-file=.env

FFMPEG_NPM_VERSION := 5.3.0
FFMPEG_DIR := $(CURDIR)/.build/ffmpeg-$(FFMPEG_NPM_VERSION)
export PATH := $(FFMPEG_DIR):$(PATH)

# DINOv2-Small quantized ONNX used by scan challenges. Gitignored (24MB), so
# fetch-model restores it on fresh clones. Pinned to a Hugging Face revision.
MODEL_URL := https://huggingface.co/onnx-community/dinov2-small-ONNX/resolve/08c606e3123472a388efa59181b677d428f69bbd/onnx/model_quantized.onnx
MODEL_PATH := assets/models/dinov2_small_quantized.onnx
MODEL_SHA256 := 7cfc69bd1874d20b9dbecdab057f21aeac7b90c2f560bd0fb66af86c78024f62

.PHONY: build-web build-apk build-ios build-ios-ipa run-android fetch-model pub_get ensure-ffmpeg android-release-key android-fingerprints run-ios-release run-ios-debug package-android package-ios package-dist release deploy


help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}'

# Install fvm if missing, then install the Flutter SDK version pinned in .fvmrc.
ensure-fvm:
	@if command -v fvm >/dev/null 2>&1; then \
		echo "✓ FVM detected in global PATH."; \
	elif [ -x "$(FVM_STANDALONE)" ]; then \
		echo "✓ FVM detected at standalone path: $(FVM_STANDALONE)"; \
	elif [ -x "$(HOME)/.local/bin/fvm" ]; then \
		echo "✓ FVM detected at $(HOME)/.local/bin/fvm"; \
	else \
		echo "⚠️  FVM not found. Downloading via official install script..."; \
		curl -fsSL https://fvm.app/install.sh | bash; \
	fi
	@echo "Synchronizing project Flutter SDK version..."
	@FVM="$$(command -v fvm 2>/dev/null)"; \
	[ -z "$$FVM" ] && [ -x "$(FVM_STANDALONE)" ] && FVM="$(FVM_STANDALONE)"; \
	[ -z "$$FVM" ] && [ -x "$(HOME)/.local/bin/fvm" ] && FVM="$(HOME)/.local/bin/fvm"; \
	[ -z "$$FVM" ] && [ -x "$(HOME)/.pub-cache/bin/fvm" ] && FVM="$(HOME)/.pub-cache/bin/fvm"; \
	if [ -n "$$FVM" ]; then $$FVM install; else echo "fvm not found after install — is it on PATH?"; exit 1; fi

ensure-ffmpeg: ## Install FFmpeg for the ringtone asset transformer if missing
	@set -e; \
	ffmpeg="$${FFMPEG_PATH-ffmpeg}"; \
	if "$$ffmpeg" -version >/dev/null 2>&1; then \
		echo "✓ FFmpeg detected."; \
		exit 0; \
	fi; \
	if [ "$${FFMPEG_PATH+x}" = x ]; then \
		echo "FFMPEG_PATH must point to a working FFmpeg executable." >&2; \
		exit 1; \
	fi; \
	if command -v npm >/dev/null 2>&1; then \
		mkdir -p "$(FFMPEG_DIR)"; \
		tmp=$$(mktemp -d "$(FFMPEG_DIR)/install.XXXXXX"); \
		trap 'rm -rf "$$tmp"' EXIT; \
		printf '%s\n' '{"private":true,"dependencies":{"ffmpeg-static":"$(FFMPEG_NPM_VERSION)"},"allowScripts":{"ffmpeg-static":true}}' > "$$tmp/package.json"; \
		npm install --prefix "$$tmp" --no-package-lock --no-audit --no-fund; \
		binary=$$(node -p 'require(process.argv[1])' "$$tmp/node_modules/ffmpeg-static"); \
		if ! "$$binary" -version >/dev/null 2>&1; then \
			echo "ffmpeg-static did not provide a working FFmpeg for this platform." >&2; \
			exit 1; \
		fi; \
		mv -f "$$binary" "$(FFMPEG_DIR)/ffmpeg"; \
	elif command -v brew >/dev/null 2>&1; then \
		brew install ffmpeg; \
	elif command -v apt-get >/dev/null 2>&1 && [ "$$(id -u)" -eq 0 ]; then \
		apt-get update; \
		apt-get install -y ffmpeg; \
	else \
		echo "Install Node.js and npm for workspace setup, add FFmpeg to PATH, or set FFMPEG_PATH." >&2; \
		exit 1; \
	fi; \
	hash -r; \
	if ! ffmpeg -version >/dev/null 2>&1; then \
		echo "FFmpeg is unavailable on PATH after installation." >&2; \
		exit 1; \
	fi

pub_get: ensure-fvm fetch-model ## flutter pub get
	$(FLUTTER) pub get --enforce-lockfile

fetch-model: ## Download the DINOv2 ONNX model if missing
	@if [ -f "$(MODEL_PATH)" ]; then \
		echo "✓ $(MODEL_PATH) already present."; \
	else \
		echo "Downloading $(MODEL_URL)"; \
		mkdir -p assets/models; \
		curl -fL --retry 3 -o "$(MODEL_PATH).tmp" "$(MODEL_URL)" && \
		echo "$(MODEL_SHA256)  $(MODEL_PATH).tmp" | shasum -a 256 -c - && \
		mv "$(MODEL_PATH).tmp" "$(MODEL_PATH)"; \
	fi

ANDROID_DEVICE_ID ?= emulator-5554
run-android: ensure-ffmpeg pub_get ## Run on Android device/emulator
	$(FLUTTER) run -d $(ANDROID_DEVICE_ID) $(DART_DEFINES)


ANDROID_SPLIT_DEBUG_INFO_DIR=.build/android-debug-info/v$(APP_VERSION)-$(BUILD_NUM)
build-apk: ensure-ffmpeg pub_get ## Build Android release APKs (split per ABI and universal)
	@mkdir -p $(ANDROID_SPLIT_DEBUG_INFO_DIR)
	$(FLUTTER) build apk --release $(DART_DEFINES) --build-number=$(BUILD_NUM) --no-pub --obfuscate --split-debug-info=$(ANDROID_SPLIT_DEBUG_INFO_DIR) --split-per-abi --shrink

build-ios: ensure-ffmpeg pub_get ## Build iOS (release)
	$(FLUTTER) build ios --release $(DART_DEFINES) --build-number=$(BUILD_NUM) --no-pub


WEB_BUILD_ARGS := --wasm --release --build-number=$(BUILD_NUM) --no-pub --enable-wasm-deferred-loading --optimization-level=4 --pwa-strategy=none --tree-shake-icons --no-source-maps --strip-wasm

ifeq ($(CF_PAGES),1)
build-web: DART_DEFINES = $(foreach key,$(filter DART_DEFINE_%,$(.VARIABLES)),"--dart-define=$(key:DART_DEFINE_%=%)=$${$(key)}")
else
build-web: DART_DEFINES += --dart-define-from-file=.env.web
endif

build-web: ensure-ffmpeg pub_get ## Build web with WebAssembly (release)
	$(FLUTTER) build web $(WEB_BUILD_ARGS) $(DART_DEFINES)

deploy-web:
	npx wrangler pages deploy ./build/web --project-name=demo-snapwake --branch=main

build-ios-ipa: build-ios
	mkdir -p build/ios/Payload
	cp -R build/ios/iphoneos/Runner.app build/ios/Payload/
	cd build/ios && zip -r Runner.ipa Payload


android-release-key: ## Create android/app/upload-keystore.jks + android/key.properties
	@if [ -f android/app/upload-keystore.jks ]; then \
		echo "Keystore already exists — delete it first to regenerate."; \
		exit 1; \
	fi
	@if [ -z "$(STORE_PASSWORD)" ]; then \
		echo "STORE_PASSWORD is required (KEY_PASSWORD optional, defaults to it)."; \
		exit 1; \
	fi
	@keytool -genkeypair -v \
		-keystore android/app/upload-keystore.jks \
		-alias $(or $(KEY_ALIAS),upload) \
		-keyalg RSA -keysize 2048 -validity 10000 \
		-storepass "$(STORE_PASSWORD)" \
		-keypass "$(or $(KEY_PASSWORD),$(STORE_PASSWORD))" \
		-dname "$(or $(ANDROID_KEY_DNAME),CN=SnapWake,OU=Mobile,O=flrnsbt,C=FR)"
	@printf 'storePassword=%s\nkeyPassword=%s\nkeyAlias=%s\nstoreFile=upload-keystore.jks\n' \
		"$(STORE_PASSWORD)" "$(or $(KEY_PASSWORD),$(STORE_PASSWORD))" \
		"$(or $(KEY_ALIAS),upload)" > android/key.properties
	@echo "Wrote android/key.properties (gitignored). Release builds now sign with the upload key."
	@$(MAKE) android-fingerprints

# SHA-1 and SHA-256 fingerprints of every cert that can sign the app — needed for
# Firebase App Check (Play Integrity) on Android. Writes
# android/fingerprints.local.txt (gitignored) and prints it.
android-fingerprints: ## Generate SHA-1 and SHA-256 fingerprints for Firebase App Check
	@out=android/fingerprints.local.txt; \
	{ \
		echo "# App signing fingerprints (SHA-1 & SHA-256) — LOCAL ONLY, do not commit"; \
		echo "# Generated: $$(date -u +%Y-%m-%dT%H:%M:%SZ)"; \
		echo "# SnapWake (android) → SHA certificate fingerprints"; \
		echo; \
		echo "## debug (android/app/debug.keystore)"; \
		if [ -f android/app/debug.keystore ]; then \
			keytool -list -v -keystore android/app/debug.keystore \
				-alias androiddebugkey -storepass android -keypass android 2>/dev/null \
				| grep -E 'SHA1:|SHA256:' || echo "(failed to read android/app/debug.keystore)"; \
		else \
			echo "(missing — debug builds fall back to ~/.android/debug.keystore)"; \
			keytool -list -v -keystore "$$HOME/.android/debug.keystore" \
				-alias androiddebugkey -storepass android -keypass android 2>/dev/null \
				| grep -E 'SHA1:|SHA256:' || true; \
		fi; \
		echo; \
		if [ -f android/key.properties ]; then \
			store=$$(sed -n 's/^storeFile=//p' android/key.properties); \
			alias=$$(sed -n 's/^keyAlias=//p' android/key.properties); \
			spass=$$(sed -n 's/^storePassword=//p' android/key.properties); \
			kpass=$$(sed -n 's/^keyPassword=//p' android/key.properties); \
			case "$$store" in /*) ;; *) store="android/app/$$store";; esac; \
			echo "## release ($$store)"; \
			keytool -list -v -keystore "$$store" -alias "$$alias" \
				-storepass "$$spass" -keypass "$$kpass" 2>/dev/null \
				| grep -E 'SHA1:|SHA256:' || echo "(failed — check android/key.properties)"; \
		else \
			echo "## release"; \
			echo "(no android/key.properties — release builds use android/app/debug.keystore)"; \
		fi; \
	} | tee "$$out"; \
	echo; \
	echo "Saved to $$out (gitignored)."


run-ios-release: ensure-ffmpeg pub_get
	@echo "📱 Running iOS app in Release mode..."
	@$(FLUTTER) run -d $(IOS_DEVICE_ID) \
		--release \
		--no-pub \
		$(DART_DEFINES)

run-ios-debug: ensure-ffmpeg pub_get
	@echo "📱 Running iOS app in Debug mode..."
	@$(FLUTTER) run -d $(IOS_DEVICE_ID) \
		--debug \
		--no-pub \
		$(DART_DEFINES)


# ------------------------------------------------------------- packaging

# Copy the APKs produced by the Gradle ABI split (including its universal APK).
package-android: build-apk ## Build Android APKs and copy them to dist/
	@set -eu; \
	mkdir -p "$(DIST_DIR)"; \
	for abi in armeabi-v7a arm64-v8a x86_64; do \
		apk="build/app/outputs/flutter-apk/app-$$abi-release.apk"; \
		if [ ! -f "$$apk" ]; then echo "Missing expected APK: $$apk" >&2; exit 1; fi; \
		cp "$$apk" "$(DIST_DIR)/snap-wake-android-$$abi.apk"; \
	done; \
	apk=build/app/outputs/flutter-apk/app-release.apk; \
	if [ ! -f "$$apk" ]; then echo "Missing universal APK: $$apk" >&2; exit 1; fi; \
	cp "$$apk" "$(DIST_DIR)/snap-wake-android-universal.apk"; \
	echo "✓ Android APKs copied to $(DIST_DIR)"

package-ios: build-ios ## Build the iOS app and IPA and copy them to dist/
	mkdir -p "$(DIST_DIR)"
	cp -R build/ios/iphoneos/Runner.app "$(DIST_DIR)/snap-wake-ios.app"
	cd "$(DIST_DIR)" && \
		rm -rf Payload snap-wake.ipa && \
		mkdir -p Payload && \
		cp -R snap-wake-ios.app Payload/ && \
		zip -rq snap-wake.ipa Payload && \
		rm -rf Payload
	@echo "✓ iOS app and IPA copied to $(DIST_DIR)"

clean-package:
	rm -rf dist

# Keep platform builds sequential: each temporarily filters pubspec.yaml assets.
.NOTPARALLEL: package-dist
package-dist: clean-package package-android package-ios ## Build Android and iOS release artifacts in dist/

# Upload the packaged artifacts to the SnapWake GitHub release.
release:
	@if [ -z "$$(ls -A $(DIST_DIR) 2>/dev/null)" ]; then \
		echo "dist/ is empty — packaging produced no artifacts."; \
		exit 1; \
	fi
	@if ! gh release view $(RELEASE_TAG) --repo $(RELEASE_REPO) >/dev/null 2>&1; then \
		gh release create $(RELEASE_TAG) $$(find $(DIST_DIR) -maxdepth 1 -type f) \
			--repo $(RELEASE_REPO) \
			--title "SnapWake $(RELEASE_TAG)" \
			--notes "App $(APP_VERSION), build $(BUILD_NUM)" --latest; \
	else \
		gh release upload $(RELEASE_TAG) $$(find $(DIST_DIR) -maxdepth 1 -type f) \
			--repo $(RELEASE_REPO) --clobber; \
	fi
	@echo "✓ Published $(DIST_DIR)/ to $(RELEASE_TAG)"

deploy: package-dist release

clean:
	$(FLUTTER) clean
