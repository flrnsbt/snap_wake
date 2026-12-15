# SnapWake

SnapWake is a Flutter alarm app for Android and iOS. It combines native alarm scheduling with wake-up challenges: show a registered object to the camera, solve a math problem, or chain multiple challenges before the alarm can be dismissed.

Repository: <https://github.com/flrnsbt/snap_wake>

## Features

- **Alarms** — one-off and repeating alarms with labels, enable/disable toggles, ringtone selection, vibration, and optional fade-in.
- **Wake-up challenges** — challenges run in order while the alarm rings. Unknown future challenge types are skipped safely.
- **Scan challenges** — register a real-world object from multiple camera angles, then verify it on-device with a quantized DINOv2-Small ONNX model. Verification uses CLS, center-patch, and spatial-grid embeddings plus generated lighting/tilt variants.
- **Math challenges** — randomized arithmetic problems with multiple-choice answers.
- **Safety controls** — an optional 4–8 digit PIN protects the emergency cancel path; cancel availability is gated by failed attempts or scan time.
- **Sound and vibration** — bundled ringtones, custom audio import with trimming/compression, custom vibration patterns, per-alarm overrides, and a global fade-in preference.
- **Reliable ringing** — Android uses exact alarms, a foreground service, full-screen intents, boot/time-change rescheduling, and battery-optimization prompts. iOS uses AlarmKit on iOS 26+ with pre-scheduled fallback chains, notifications, and in-app audio.
- **Local-first** — alarms, preferences, registered objects, custom sounds, and challenge progress are stored on device. Camera frames and embeddings are processed locally.
- **Localization and theme** — English and French UI with system/light/dark theme support.
- **Launcher shortcut** — quick action to create a new alarm on supported mobile platforms.

## Platform support

| Platform | Support | Notes |
| --- | --- | --- |
| Android | Primary target | Native Kotlin scheduler, ringing service, permissions, and boot recovery. |
| iOS | Primary target | Swift AlarmKit/notification/audio implementation; deployment target is iOS 16, AlarmKit features require iOS 26+. |
| Web | Foreground demo | Scheduled alarms ring and open their configured challenges while the tab is visible. Click or tap the page to enable sound. Camera challenges require HTTPS or localhost and browser camera access. |

## Tech stack

- Flutter/Dart with Flutter stable via FVM
- `flutter_bloc`, `provider`, `go_router`, `equatable`
- `shadcn_ui` and `material_ui` for the UI layer
- Hive CE for local preferences and alarm storage
- `flutter_secure_storage` for the challenge safety PIN
- `camera`, `image`, and `flutter_onnxruntime` for on-device scan challenges
- `audioplayers`, `ffmpeg_kit_flutter_new_audio`, `file_picker`, and `path_provider` for custom sounds
- `permission_handler`, `app_settings`, `vibration`, and `quick_actions`
- Kotlin native code under `android/` and Swift native code under `ios/`

## Project layout

```text
lib/
  app/                 App composition and GoRouter configuration
  core/
    localization/      ARB files, generated localizations, locale state
    ml/                Image tensors, DINOv2 embeddings, virtual augmentation
    services/          Permissions, storage, quick actions
    theme/             Theme state and definitions
    widgets/           Shared UI primitives
  features/
    alarm/             Alarm models, scheduling bridge, challenges, screens
    audio_editor/      Audio trimming UI and compression helpers
    camera/            Camera service and preview widgets
    donate/            Optional external support links
    ringtone/          Ringtones, custom sounds, vibration patterns
    settings/          Settings screen
test/                  Flutter unit/widget tests
android/               Android manifest, Kotlin alarm scheduler/ringing service
ios/                   iOS plist, Swift AlarmKit/notification/audio bridge
assets/
  icons/               App icon assets
  ringtones/           Bundled alarm sounds transformed per platform
web/
  models/              Gitignored DINOv2 ONNX model, restored by make fetch-model
```

## Getting started

### Prerequisites

- FVM is recommended. The project pins Flutter `stable` in `.fvmrc`; `make` targets can install FVM and the SDK if needed.
- Dart SDK `^3.14.2` through the selected Flutter SDK.
- Android SDK/NDK and an Android device or emulator for Android development.
- Xcode and an iOS device or simulator for iOS development.

### Install dependencies

```sh
make pub_get
```

This installs/synchronizes FVM, downloads the pinned DINOv2 ONNX model when missing, and runs `flutter pub get --enforce-lockfile`.

Local Makefile run and build targets read the gitignored `.env` file. An empty file is enough to build without donate links.

```sh
touch .env
```

Optional donate-link variables:

```dotenv
KOFI_URL=https://example.com/your-kofi-page
GITHUB_SPONSORS_URL=https://example.com/your-sponsors-page
```

### Build for Cloudflare Pages

Set the build command to `make build-web` and the output directory to `build/web`. Under **Settings → Variables and Secrets**, prefix public build variables with `DART_DEFINE_`. The build strips that prefix, so `DART_DEFINE_KOFI_URL` becomes `KOFI_URL` and `DART_DEFINE_GITHUB_SPONSORS_URL` becomes `GITHUB_SPONSORS_URL` in the web app.

When FFmpeg is missing, `make build-web` uses npm to install it under `.build/` without elevated privileges. You can also set `FFMPEG_PATH` to an existing executable.

### Run the app

```sh
# Android; defaults to emulator-5554
ANDROID_DEVICE_ID=your-device-id make run-android

# iOS debug or release
IOS_DEVICE_ID=your-device-id make run-ios-debug
IOS_DEVICE_ID=your-device-id make run-ios-release
```

Equivalent manual Flutter commands:

```sh
fvm flutter pub get --enforce-lockfile
fvm flutter gen-l10n
fvm flutter run
```

### Verify changes

```sh
fvm flutter analyze
fvm flutter test
```

## Build and release

```sh
make build-apk       # Android release APKs, split per ABI plus universal
make build-ios       # iOS release build
make package-android # Copy Android APKs to dist/
make package-ios     # Copy iOS app/IPA to dist/
make package-dist    # Build and package Android + iOS artifacts
make help            # List Makefile targets
```

Android release signing uses `android/key.properties` and `android/app/upload-keystore.jks`. Generate them with:

```sh
STORE_PASSWORD=your-store-password \
KEY_PASSWORD=your-key-password \
KEY_ALIAS=upload \
make android-release-key
```

`KEY_PASSWORD` defaults to `STORE_PASSWORD`, and `KEY_ALIAS` defaults to `upload`. To regenerate signing fingerprints for services such as Firebase App Check/Play Integrity:

```sh
make android-fingerprints
```

`make release` publishes the contents of `dist/` to the configured GitHub release repository/tag using `gh`. `make deploy` runs packaging and release publishing together.

## Configuration

- `.env` — optional compile-time donate links (`KOFI_URL`, `GITHUB_SPONSORS_URL`).
- `web/models/dinov2_small_quantized.onnx` — gitignored ONNX model restored by `make fetch-model` from a pinned Hugging Face revision with SHA-256 verification. The app downloads it at runtime from `WEB_APP_ORIGIN` (falling back to Hugging Face) and caches it in the app-support directory.
- `android/key.properties` and `android/app/upload-keystore.jks` — gitignored Android release signing files.
- `android/fingerprints.local.txt` — gitignored local certificate fingerprints.

## Permissions and privacy

SnapWake requests only the permissions needed for its features:

- Android: camera for scan challenges, notifications, exact alarms, full-screen intents, foreground media playback, boot/time-change recovery, vibration, and optional battery-optimization exemption.
- iOS: camera for scan challenges, notification authorization, audio background mode, and AlarmKit authorization on iOS 26+.

Alarm data, registered object photos/embeddings, custom ringtones, vibration patterns, theme/language preferences, and challenge attempt counters are stored locally. The optional safety PIN is stored in platform secure storage. There is no SnapWake backend account system; inference runs on device.

## Troubleshooting

- **Model missing on a fresh clone:** run `make fetch-model` or `make pub_get`.
- **`.env` missing on a local build:** create an empty `.env` file before running the Makefile target.
- **Android alarm does not fire reliably:** grant notification, exact-alarm, and full-screen-intent permissions; consider the battery-optimization exemption prompted by the app.
- **iOS challenge alarm behavior differs by OS version:** AlarmKit is available on iOS 26+; older supported versions use the app's notification/audio fallback path.
- **Localization files missing:** run `fvm flutter gen-l10n`.

## Development notes

- Alarm scheduling crosses the Dart/native boundary through `AlarmPlatformBridge` (`top.floriansabate.snapwake/alarm` method/event channels).
- Alarm and scan challenge UI is loaded through deferred imports to keep startup work smaller.
- Alarm challenge types are serialized with a `type` discriminator, so new challenge kinds can be added without breaking stored alarms.
