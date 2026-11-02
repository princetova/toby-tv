# TOBY TV Mobile Application

This directory contains the Flutter application for TOBY TV. In addition to the
approved splash and onboarding experience, the application includes Firebase
account flows, a single viewing profile, catalogue discovery, My List, viewing
progress, and the in-progress v0.7 authenticated signed-playback slice.

## Requirements

- Flutter 3.44.3 stable or a compatible approved 3.44 patch version
- Dart 3.12.2 or the version bundled with the approved Flutter SDK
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
flutter run -d chrome --web-port 5000
```

From VS Code, select the **TOBY TV Web** launch configuration and choose
**Run Without Debugging**. Start the NestJS API on port `3000` first; the
configuration launches Chrome on port `5000` and points Flutter at the local
API under `http://localhost:3000/api/v1/`.

For a hosted or non-local preview, provide the API origin explicitly. The
value is compiled into the Flutter build and must be an HTTPS URL outside a
local development machine; never put credentials or Firebase/Mux secrets in
`--dart-define` values.

```text
flutter run -d chrome --web-port 5000 --dart-define=API_BASE_URL=https://api.example.invalid/api/v1/
flutter build web --release --dart-define=API_BASE_URL=https://api.example.invalid/api/v1/
```

The development API defaults to `http://localhost:3000/api/v1` in Chrome.
Playback requests a fresh temporary Mux session from NestJS immediately before
the player opens; Flutter does not construct or persist signed playback URLs.
Web support is included only for local development and Chrome UI preview. Web is
not an approved TOBY TV production platform.

## Run on Android

Connect an Android device with USB debugging enabled or start an Android emulator, then list available devices:

```text
flutter devices
```

Run using the selected device identifier:

```text
flutter run -d <android-device-id>
```

The Android emulator defaults to `http://10.0.2.2:3000/api/v1`. For a physical
device or another environment, provide the API base URL explicitly:

```text
flutter run --dart-define=API_BASE_URL=http://<development-host>:3000/api/v1/
```

Only the debug Android manifest permits cleartext HTTP for local development.
Production endpoints must use HTTPS.

## Run tests

```text
flutter test
```

## Run static analysis

```text
flutter analyze
```

## Authentication development notes

- Start PostgreSQL and the API using [`apps/api/README.md`](../api/README.md).
- Firebase Authentication sends verification and password-reset links and
  persists the signed-in user using its platform SDK.
- Flutter sends only a Firebase ID token to NestJS for TOBY TV profile access;
  raw passwords and Firebase refresh tokens never reach the API.
- `google-services.json` configures the registered Android application, while
  `firebase_options.dart` configures the existing Web and Android apps.

## Current limitations

- The implemented product UI covers splash, onboarding, account creation,
  email verification, email/password sign-in, profile entry, profile editing,
  account details, responsive bottom navigation, catalogue browsing, movie and
  series details, season selection, episode information and sign out.
- Optional email-code/passwordless sign-in remains disabled.
- Firebase password-reset email is implemented; compromised-password screening
  remains a future production control.
- Profile avatar uploads remain future work; a saved resolved HTTPS avatar is
  displayed when available, otherwise the profile uses neutral initials.
- Home, server-backed Search, My List and Continue Watching are implemented for
  the v0.6 feature checkpoint; recommendation ranking and cloud-persisted search
  history are not claimed.
- Catalogue artwork slots consume fully resolved HTTPS references returned by
  NestJS and remain independent of the eventual storage or CDN provider.
- Title Operations supports first-class custom poster and backdrop management
  for `SUPER_ADMIN` and `CONTENT_ADMIN`. Flutter selects and previews JPEG, PNG,
  or WebP files, uploads with short-lived server-issued authorization, and never
  receives object-storage credentials. Recommended sizes are 2:3 poster and
  16:9 backdrop.
- Missing, invalid or failed artwork references use a neutral branded fallback;
  media upload and production artwork management remain future work.
- Public CC-licensed Mux HLS demo playback and profile-scoped progress are
  implemented; protected ingest, signed playback and production monitoring are
  deferred to v0.7.
- The backend currently contains authentication, single-profile, catalogue,
  discovery and health modules.
- The Admin dashboard and secure title operations are implemented; custom
  artwork upload remains unavailable until the documented object-storage bucket
  is provisioned and configured.
- Production deployment, signing, monitoring, and release configuration are not included.
