# Changelog

All notable changes to TOBY TV will be documented in this file. The format follows the principles of Keep a Changelog, and the project intends to use Semantic Versioning once release artifacts exist.

## [Unreleased]

Future work only.

### v0.9 release-candidate validation

- Manual acceptance passed for administrator access, catalogue inspection,
  secure upload state handling, retry/error recovery, publication gates,
  signed Big Buck Bunny playback, artwork retry, Continue Watching resume, and
  generic non-admin authorization failures.

## [0.8.0] - 2026-08-13

### Added

- Server-resolved Firebase administrator authorization with separated content,
  rights-review and super-administrator capabilities and no client-controlled
  role input.
- Rights-evidence records, draft/review/approved/published/unpublished/archive
  lifecycle controls, and database-enforced immutable administrator audit
  events.
- A responsive TOBY TV Flutter admin dashboard with summary cards, catalogue
  filters, metadata editing, rights review, confirmation dialogs and audit
  history.
- Draft-only secure Mux Direct Upload ingestion for content/super administrators,
  with persistent upload/processing/ready/failure/cancellation states and
  duplicate-active-job prevention.
- Raw-body verified, replay-safe Mux webhook processing that attaches only a
  signed Playback ID after asset readiness and never restores public playback.
- A responsive Flutter media-ingestion panel with local video selection,
  direct-upload progress, processing refresh, safe failure/retry and cancellation
  states.

### Security

- Viewer catalogue, discovery and playback now fail closed unless a title is
  published and has approved rights evidence valid at the current server time.
- Added an explicit, one-time development administrator bootstrap that remains
  disabled unless every safety flag is set and refuses to run after the first
  administrator exists.
- Mux API credentials, webhook secrets and URL-signing private keys remain
  backend-only; temporary Direct Upload URLs are neither persisted nor logged.
- Publication now requires ready protected media, complete metadata, a current
  availability window and currently valid approved rights evidence.

### Validated

- Manually accepted the development Admin dashboard in Chrome: administrator
  sign-in and server-resolved role access worked, catalogue inspection worked,
  ingestion status and retry/error states were visible, and publication gates
  remained enforced without valid rights and protected media.

### Deferred

- Private rights-document storage, production-scale ingest automation, worker
  recovery, broader monitoring and production administrator provisioning remain
  future milestones.

## [0.7.0] - 2026-08-11

### Added

- Firebase-protected playback-session creation for currently published and
  available movie or episode media owned through the account's sole profile.
- Server-generated, approximately five-minute Mux RS256 playback URLs with
  viewer-safe failures, no-store responses, and endpoint rate limiting.
- Flutter playback-session fetching, one automatic refresh after a failed
  signed session, and clear offline, unavailable, expired, and retry states.
- Server-signed, short-lived Mux thumbnail URLs for protected catalogue
  artwork, with expiry metadata and authenticated reload/retry behavior.

### Security

- Catalogue and discovery responses now expose only playback availability;
  Mux playback IDs, permanent stream URLs, API credentials, and signing keys
  remain outside viewer catalogue responses.
- The legacy public Big Buck Bunny Playback ID was removed from Mux after
  verifying the ready asset, separate signed policy, zero database dependencies,
  rejected unsigned access, and preservation of signed playback delivery.

### Fixed

- Made the playback-session POST contract explicitly return HTTP 200 so Flutter
  accepts a successfully created temporary signed session instead of rejecting
  NestJS's default 201 response before HLS initialization.
- Preserved an initialized Chrome player when asynchronous autoplay requires a
  user gesture, while retaining one safe session refresh for real playback
  authorization or initialization failures.

### Validated

- Accepted final signed-only Big Buck Bunny playback after public-ID removal,
  with playback observed successfully at 2:32 on 2026-08-11.
- Retained focused automated coverage for progress saving, Continue Watching
  population, and resume seeking; the final post-removal manual check did not
  repeat the earlier saved-position resume flow.

### Deferred

- Production-scale protected ingest, rights administration, broader monitoring,
  operational recovery, licensed-content onboarding, and additional visual
  polish remain assigned to later milestones.

## [0.6.0] - 2026-08-09

### Added

- Profile-scoped My List and watch-progress storage with database-enforced
  duplicate prevention and authenticated ownership boundaries.
- An honest discovery Home with featured catalogue content, Continue Watching,
  My List, Recently Added, Movies, Series and Animation rails populated only
  when visible catalogue data exists.
- Debounced catalogue search with bounded queries, movie/series filtering and
  stable cursor pagination.
- Dedicated responsive My List and Continue Watching experiences with empty,
  loading, offline, error, retry and removal flows.
- Resume, throttled progress synchronization, forced pause/lifecycle/exit saves,
  completion handling and Replay in the Mux Flutter player.

### Security

- My List and viewing progress resolve ownership through the verified Firebase
  uid and sole viewing profile; unavailable or unpublished titles fail closed.

### Validated

- Completed the manual authenticated Chrome flow for My List, catalogue search,
  progress saving, Continue Watching, playback resume, refresh persistence and
  account isolation.

### Deferred

- Additional visual polish and broader catalogue population remain planned for
  later product work.

## [0.5.0] - 2026-08-08

### Added

- An authenticated non-personalized catalogue browser with movie/series and
  genre filters, responsive fictional title artwork and stable pagination.
- Cinematic movie and series details, an accessible season selector, ordered
  episode lists and individual episode information.
- Additive PostgreSQL catalogue, genre, season and episode models with durable
  ordering, publication and availability constraints.
- Firebase-protected NestJS catalogue browsing and detail endpoints that expose
  only published, currently available viewer metadata.
- A fail-closed, insert-only fictional development catalogue seed command.
- Public Mux HLS playback of the CC BY 3.0 Big Buck Bunny demonstration without
  storing the source video, Mux credentials or private playback tokens.
- A responsive Flutter movie player with loading and error states, play/pause,
  seeking, elapsed and total duration, Retry, Back, fullscreen presentation and
  lifecycle-safe controller cleanup on Android and Web.
- Catalogue playback and rights metadata for provider, public playback ID,
  licence, attribution and source URL, including visible Blender Foundation
  attribution on the Big Buck Bunny details screen.

### Changed

- The v0.4 Home placeholder now hosts the v0.5 non-personalized catalogue while
  Search, personalized discovery, downloads and protected production playback
  remain bounded later milestones.

### Validated

- Completed manual Chrome playback of Big Buck Bunny through the authenticated
  Flutter Web, NestJS catalogue and Supabase PostgreSQL development path.
- Confirmed formatting, Flutter analysis, all 120 Flutter tests, the Flutter
  Web release build, API health, additive migration status and repository
  hygiene.

### Boundaries

- This release does not claim production DRM, signed playback authorization,
  downloads, protected ingest or licensed commercial catalogue content.

## [0.4.0] - 2026-08-07

### Added

- A Firebase-owned single viewing profile experience with profile entry,
  loading transition, responsive bottom navigation and a More account sheet.
- Functional Manage Profile, Account and Sign Out destinations, plus bounded
  App Settings and Help placeholders for later milestones.
- Authenticated viewing-profile GET, create and update endpoints scoped only
  by the verified Firebase uid.
- A non-destructive `viewing_profiles` migration whose unique `user_id`
  constraint enforces one profile per TOBY TV account.

### Changed

- The protected post-authentication destination now enters the account's sole
  viewing profile instead of the v0.3 authenticated foundation placeholder.
- The roadmap marks v0.3.0 and v0.4.0 complete.

### Product review

- The Account and Single Profile milestone was accepted for this checkpoint;
  additional visual polish was intentionally deferred.

## [0.3.0] - 2026-08-06

### Added

- The approved NestJS, Prisma ORM, and PostgreSQL backend architecture for
  v0.3.0 authentication.
- Reviewed authentication API, database, session, and security contracts.
- A PostgreSQL migration for users, email-verification challenges, and rotating
  authentication sessions.
- NestJS registration, resend, email verification, login, refresh, logout, and
  current-user endpoints with validation and rate limiting.
- Flutter Create Account, Verify Email, Sign In Email, and Sign In Password
  screens using the TOBY TV authentication visual system.
- Secure Flutter session persistence, startup refresh, protected navigation,
  and sign out.
- Firebase Authentication for email/password registration, verification links,
  reset links, persisted sessions, and sign-out.
- Firebase Admin ID-token verification and authenticated PostgreSQL profile
  synchronization through NestJS.
- A non-destructive Prisma migration linking users to a unique Firebase uid
  while retaining historical custom-auth tables.

### Changed

- Onboarding Sign In and Get Started actions now open their real v0.3.0 flows
  instead of the temporary foundation destination.
- The active authentication runtime no longer sends raw passwords to NestJS or
  uses custom verification-code, password-hash, or refresh-session handling.

### Validated

- Completed a manual Flutter Web end-to-end flow covering registration,
  Firebase account creation, NestJS ID-token verification, Supabase PostgreSQL
  profile synchronization, verification-email delivery, email-link
  verification, authenticated navigation, sign-out, and sign-in.

## [0.2.0] — Design System and Onboarding — 2026-07-30

### Added

- A cinematic splash animation using one coordinated Flutter
  timeline and the seven approved TOBY TV image assets.
- Responsive blue-and-black tile, brush sequence, gradient sweep,
  orb-and-wordmark phase, and final diamond reveal.
- Reduced-motion splash behaviour and focused splash tests.
- Initial TOBY TV design-system documentation for brand colour, splash
  background, approved asset usage, glow, and brand independence.
- Responsive Onboarding Screen 1 with the approved poster collage,
  corrected free-streaming copy, two-page flow indicator, and accessible
  Sign In and Get Started actions.
- Reusable TOBY TV wordmark, primary button, onboarding typography, and
  responsive hero-card components.
- Onboarding Screen 2 as a bounded carousel card using the development
  collage, subscription-safe benefits, a semantic heading, and
  accessible benefit rows.
- A two-card horizontal `PageView` with local controller state, swipe
  navigation, and one shared animated page index.

### Changed

- Application navigation now begins at `/splash` and transitions once to
  `/onboarding`; Sign In and Get Started on both onboarding screens
  temporarily continue to the existing `/foundation` development
  destination.
- Splash motion now uses an 11.75-second timeline, a 4.02-second
  overlapping brush sequence, stage-specific brush and tile positions,
  and a right-origin diamond cover.
- The post-brush transition now preserves brush-six overlap while the
  luminous tile expands, floods the viewport diagonally, reforms as one
  large tilted tile, and contracts continuously into the wordmark orb.
- Splash assets are prepared before the coordinated timeline begins so
  all six brush stages render reliably in order on the Web preview.
- The larger wordmark now extends from behind the fixed orb through an
  800-millisecond clipped horizontal reveal, holds for 1.05 seconds,
  and retracts through a 750-millisecond reverse clip instead of fading
  away.
- Splash bar, tile, orb, and diamond rendering now shares dark-core
  surfaces, directional brand-blue illumination, layered near and
  atmospheric glow, and subtle timeline-driven light variation.
- Onboarding copy now describes movies and shows without “Games” or
  pricing language, removes the unexplained three-dot menu, and uses a
  normal forward arrow instead of external-link iconography.
- Screen 2 uses “No subscription required” instead of “Cancel anytime”
  and “Fresh titles added regularly” instead of an unconfirmed weekly
  release promise.
- The onboarding shell now keeps its header, background, indicator,
  account prompt, and actions stationary while only the bounded card
  viewport slides horizontally.
- The shared indicator announces and displays the active card, while
  Sign In and Get Started retain the temporary `/foundation`
  destination.

### Validated

- Source formatting with `dart format lib test`.
- Dependency resolution with `flutter pub get`.
- Static analysis with `flutter analyze`.
- The complete 50-test Flutter suite with `flutter test`.
- Web compilation with `flutter build web`.
- Android debug compilation with `flutter build apk --debug`.
- Repository whitespace and conflict-marker checks.

## [0.1.0] — Project Foundation — 2026-07-28

### Added

- Flutter application foundation under `apps/mobile` for Android, iOS, and
  development-preview Web.
- Initial Riverpod application scope, GoRouter navigation, Material
  theming, centralized design tokens, development foundation screen, and
  smoke test.
- Mobile setup, validation, platform limitation, and Chrome preview
  documentation.

### Validated

- Dependency resolution with `flutter pub get`.
- Static analysis with `flutter analyze`.
- Automated tests with `flutter test`.
- Successful Chrome development launch.
- Repository whitespace validation with `git diff --check`.

## [0.0.1] — Planning and Architecture — 2026-07-28

### Added

- Initial TOBY TV product and repository documentation.
- Approved five-system architecture overview.
- Decision to use a modular-monolith backend for Version 1.
- Roadmap from planning through the Version 1 production release.
- Contribution, security, environment-example, and ignore-file foundations.
- Documentation areas for ADRs, versions, database, API, security, video pipeline, and handover.
