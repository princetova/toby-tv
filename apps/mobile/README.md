# TOBY TV Mobile Application

This directory contains the Flutter foundation for the TOBY TV mobile application. The current interface is a temporary development screen for validating project structure, startup, navigation, theming, and tests. It is not the final TOBY TV user interface.

## Requirements

- Flutter 3.44.1 stable or a compatible approved version
- Dart 3.12.1 or the version bundled with the approved Flutter SDK
- Android SDK and an Android device for Android development
- Xcode and macOS for iOS builds and device testing
- Google Chrome for the local Web development preview

Check the local toolchain before development:

```text
flutter --version
flutter doctor
```

## Install dependencies

From `apps/mobile`:

```text
flutter pub get
```

## Run in Chrome

Confirm that Chrome is available:

```text
flutter devices
```

Launch the development preview:

```text
flutter run -d chrome
```

Web support is included only for local development and Chrome UI preview. Web is not an approved TOBY TV production platform.

## Run on Android

Connect an Android device with USB debugging enabled or start an Android emulator, then list available devices:

```text
flutter devices
```

Run using the selected device identifier:

```text
flutter run -d <android-device-id>
```

## Run tests

```text
flutter test
```

## Run static analysis

```text
flutter analyze
```

## Current limitations

- The screen is a development foundation screen, not final product UI.
- The full Figma design has not been recreated.
- Authentication, accounts, and the single-profile experience are not implemented.
- Movies, series, episodes, search, My List, and Continue Watching are not implemented.
- Video processing, HLS playback, storage, and CDN delivery are not implemented.
- Backend, database, and admin-dashboard applications do not exist yet.
- Production deployment, signing, monitoring, and release configuration are not included.
