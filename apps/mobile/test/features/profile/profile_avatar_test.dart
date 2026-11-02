import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/admin/data/admin_artwork_upload.dart';
import 'package:toby_tv/features/auth/application/auth_controller.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';
import 'package:toby_tv/features/auth/data/firebase_auth_gateway.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/product/application/connectivity_status.dart';
import 'package:toby_tv/features/product/application/offline_session_cache.dart';
import 'package:toby_tv/features/profile/application/viewing_profile_controller.dart';
import 'package:toby_tv/features/profile/application/public_profile_controller.dart';
import 'package:toby_tv/features/profile/data/public_profile_repository.dart';
import 'package:toby_tv/features/profile/domain/public_profile.dart';
import 'package:toby_tv/features/profile/data/profile_avatar_upload.dart';
import 'package:toby_tv/features/profile/data/viewing_profile_repository.dart';
import 'package:toby_tv/features/profile/domain/viewing_profile.dart';
import 'package:toby_tv/features/profile/presentation/manage_profile_screen.dart';
import 'package:toby_tv/features/profile/presentation/widgets/profile_avatar.dart';

const user = AuthUser(
  id: 'fixture-account',
  displayName: 'Account',
  email: 'viewer@example.test',
);
const auth = AuthState.authenticated(user, firebaseUid: 'fixture-owner');
const original = ViewingProfile(
  id: 'profile-a',
  publicProfileId: 'public-a',
  name: 'Original',
  bio: 'Old bio',
);
const updated = ViewingProfile(
  id: 'profile-a',
  publicProfileId: 'public-a',
  name: 'Latest',
  bio: 'New bio',
  avatarKey:
      'https://cdn.example.test/profile-avatars/11111111-1111-4111-8111-111111111111.png?v=1',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'upload uses direct PUT; finalization waits for storage acknowledgment',
    () async {
      final transfer = _Transfer();
      final paths = <String>[];
      final firebase = _Firebase();
      final client = MockClient((request) async {
        paths.add(request.url.path);
        expect(request.headers['authorization'], 'Bearer fixture-token');
        if (request.url.path.endsWith('/uploads')) {
          expect(jsonDecode(request.body), {
            'mimeType': 'image/png',
            'fileSizeBytes': 3,
          });
          return http.Response(
            jsonEncode({
              'uploadId': '11111111-1111-4111-8111-111111111111',
              'uploadUrl': 'https://storage.example.test/pending',
              'requiredHeaders': {'content-type': 'image/png'},
            }),
            201,
          );
        }
        return http.Response(
          jsonEncode({
            'id': updated.id,
            'name': updated.name,
            'avatarKey': updated.avatarKey,
          }),
          201,
        );
      });
      final repo = HttpProfileAvatarRepository(
        AuthApiClient(client: client),
        firebase,
        transfer,
      );
      final pending = repo.upload(Uint8List.fromList([1, 2, 3]));
      await Future<void>.delayed(Duration.zero);
      expect(paths.length, 1);
      expect(transfer.calls, 1);
      transfer.done.complete();
      expect((await pending).avatarKey, updated.avatarKey);
      expect(paths.length, 2);
      expect(firebase.refreshes, [false, false]);
    },
  );

  test(
    'failed direct upload never finalizes and contains no provider error details',
    () async {
      final transfer = _Transfer();
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        return http.Response(
          jsonEncode({
            'uploadId': '11111111-1111-4111-8111-111111111111',
            'uploadUrl': 'https://storage.example.test/pending',
            'requiredHeaders': {'content-type': 'image/png'},
          }),
          201,
        );
      });
      final repo = HttpProfileAvatarRepository(
        AuthApiClient(client: client),
        _Firebase(),
        transfer,
      );
      final pending = repo.upload(Uint8List.fromList([1]));
      final assertion = expectLater(
        pending,
        throwsA(
          isA<AuthApiException>().having(
            (e) => e.message,
            'safe message',
            isNot(contains('provider detail')),
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      transfer.done.completeError(Exception('provider detail'));
      await assertion;
      expect(requests, 1);
    },
  );

  test(
    'avatar mutation is deduplicated, confirms once, and invalidates only self public profile',
    () async {
      final public = _PublicRepository();
      final fixture = _Fixture(public: public);
      addTearDown(fixture.container.dispose);
      // Observe self through the same container; an unrelated family must survive.
      final self = fixture.container.listen(
        publicProfileProvider('public-a'),
        (_, _) {},
      );
      final other = fixture.container.listen(
        publicProfileProvider('public-b'),
        (_, _) {},
      );
      addTearDown(self.close);
      addTearDown(other.close);
      await fixture.container.read(publicProfileProvider('public-a').future);
      await fixture.container.read(publicProfileProvider('public-b').future);
      await fixture.load();
      final controller = fixture.controller;
      final first = controller.uploadAvatar(Uint8List(1));
      final second = controller.uploadAvatar(Uint8List(1));
      await Future<void>.delayed(Duration.zero);
      expect(fixture.avatar.calls, 1);
      expect(fixture.value.name, 'Original');
      fixture.avatar.pending.complete(updated);
      await Future.wait([first, second]);
      await fixture.container.read(publicProfileProvider('public-a').future);
      expect(fixture.value.avatarKey, updated.avatarKey);
      expect(fixture.cache.snapshot?.profile?.bio, 'New bio');
      expect(public.calls['public-a'], 2);
      expect(public.calls['public-b'], 1);
    },
  );

  test(
    'failed upload preserves previous profile; retry can succeed; removal clears reference',
    () async {
      final f = _Fixture();
      addTearDown(f.container.dispose);
      await f.load();
      final pending = f.controller.uploadAvatar(Uint8List(1));
      final assertion = expectLater(pending, throwsA(isA<AuthApiException>()));
      await Future<void>.delayed(Duration.zero);
      f.avatar.pending.completeError(avatarUploadFailure);
      await assertion;
      expect(f.value, original);
      f.avatar.pending = Completer<ViewingProfile>()..complete(updated);
      await f.controller.uploadAvatar(Uint8List(1));
      expect(f.value.avatarKey, updated.avatarKey);
      await f.controller.removeAvatar();
      expect(f.value.avatarKey, isNull);
      expect(f.avatar.removes, 1);
    },
  );

  test(
    'online startup presents matching cache first and quietly obtains latest server presentation',
    () async {
      final f = _Fixture(cached: original);
      addTearDown(f.container.dispose);
      final response = Completer<ViewingProfile>();
      f.repository.pending = response.future;
      expect((await f.load()).name, 'Original');
      await Future<void>.delayed(Duration.zero);
      expect(f.repository.gets, 1);
      expect(f.value.name, 'Original');
      final refresh = f.controller.refreshPresentation();
      response.complete(updated);
      await refresh;
      expect(f.value.name, 'Latest');
      expect(f.repository.gets, 1);
      expect(f.cache.snapshot?.profile?.avatarKey, updated.avatarKey);
    },
  );

  test(
    'offline cache performs no GET and reconnect revalidates without losing visible profile',
    () async {
      final f = _Fixture(cached: original, offline: true);
      addTearDown(f.container.dispose);
      await f.load();
      expect(f.repository.gets, 0);
      await f.controller.refreshPresentation();
      expect(f.repository.gets, 0);
      final response = Completer<ViewingProfile>();
      f.repository.pending = response.future;
      f.authController.setAuth(auth);
      await Future<void>.delayed(Duration.zero);
      expect(f.value.name, 'Original');
      expect(f.repository.gets, 1);
      response.complete(updated);
      await f.controller.refreshPresentation();
      expect(f.value.name, 'Latest');
    },
  );

  test(
    'failed background refresh preserves cache, while explicit server rejection does not',
    () async {
      final f = _Fixture();
      addTearDown(f.container.dispose);
      await f.load();
      f.repository.failure = const AuthApiException(
        code: 'NETWORK_ERROR',
        message: 'Offline',
      );
      await f.controller.refreshPresentation();
      expect(f.value, original);
      f.repository.failure = const AuthApiException(
        code: 'UNAUTHORIZED',
        message: 'Authentication required.',
        statusCode: 401,
      );
      await f.controller.refreshPresentation();
      expect(f.authController.state.requireValue.isAuthenticated, isFalse);
    },
  );

  test('late upload response cannot publish after sign-out', () async {
    final f = _Fixture();
    addTearDown(f.container.dispose);
    await f.load();
    final pending = f.controller.uploadAvatar(Uint8List(1));
    final assertion = expectLater(pending, throwsA(isA<AuthApiException>()));
    await Future<void>.delayed(Duration.zero);
    f.authController.setAuth(const AuthState.unauthenticated());
    await Future<void>.delayed(Duration.zero);
    f.avatar.pending.complete(updated);
    await assertion;
    expect(f.cache.snapshot?.profile?.avatarKey, isNull);
    expect(
      f.container.read(viewingProfileControllerProvider).value?.avatarKey,
      isNull,
    );
  });

  test(
    'confirmed name/bio edits survive cache and cannot be overwritten by an older refresh',
    () async {
      final f = _Fixture();
      addTearDown(f.container.dispose);
      await f.load();
      final response = Completer<ViewingProfile>();
      f.repository.pending = response.future;
      final refresh = f.controller.refreshPresentation();
      await f.controller.updateProfile(name: ' Renamed ', bio: ' New ');
      response.complete(original);
      await refresh;
      expect(f.value.name, 'Renamed');
      expect(f.value.bio, 'New');
      expect(f.cache.snapshot?.profile?.name, 'Renamed');
    },
  );

  test(
    'offline profile mutations are rejected before any repository call',
    () async {
      final f = _Fixture(cached: original, offline: true);
      addTearDown(f.container.dispose);
      await f.load();
      await expectLater(
        f.controller.uploadAvatar(Uint8List(1)),
        throwsA(isA<AuthApiException>()),
      );
      await expectLater(
        f.controller.removeAvatar(),
        throwsA(isA<AuthApiException>()),
      );
      await expectLater(
        f.controller.updateProfile(name: 'Offline change', bio: null),
        throwsA(isA<AuthApiException>()),
      );
      expect(f.avatar.calls, 0);
      expect(f.avatar.removes, 0);
      expect(f.repository.current.name, 'Original');
    },
  );

  test(
    'Profile Entry connectivity restoration validates auth then refreshes identity',
    () async {
      final f = _Fixture(cached: original, offline: true);
      addTearDown(() async {
        f.container.dispose();
        await f.network.changes.close();
      });
      final mountedProfile = f.container.listen(
        viewingProfileControllerProvider,
        (_, _) {},
      );
      addTearDown(mountedProfile.close);
      await f.load();
      await f.container.read(onlineStatusProvider.future);
      await Future<void>.delayed(Duration.zero);
      expect(f.network.changes.hasListener, isTrue);
      f.network.changes.add(false);
      await Future<void>.delayed(Duration.zero);
      f.repository.current = updated;
      f.network.changes.add(true);
      await Future<void>.delayed(Duration.zero);
      expect(f.authController.revalidations, 1);
      await f.controller.refreshPresentation();
      expect(f.value.avatarKey, updated.avatarKey);
    },
  );

  testWidgets(
    'selected photo previews locally; save uploads once; leaving while uploading is safe',
    (tester) async {
      final bytes = await tester.runAsync(_png);
      final picker = _Picker(bytes!);
      final f = _Fixture(picker: picker);
      addTearDown(f.container.dispose);
      await f.load();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: f.container,
          child: const MaterialApp(
            home: ManageProfileScreen(profile: original),
          ),
        ),
      );
      await tester.tap(find.text('Change photo'));
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
      expect(f.avatar.calls, 0);
      await tester.ensureVisible(find.text('Save profile'));
      await tester.tap(find.text('Save profile'));
      await tester.pump();
      expect(f.avatar.calls, 1);
      await tester.pumpWidget(const SizedBox());
      f.avatar.pending.complete(updated);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('photo removal shows fallback and waits for Save confirmation', (
    tester,
  ) async {
    final f = _Fixture();
    f.repository.current = updated;
    addTearDown(f.container.dispose);
    await f.load();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: f.container,
        child: const MaterialApp(home: ManageProfileScreen(profile: updated)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove photo'));
    await tester.pump();
    expect(
      tester.widget<ProfileAvatar>(find.byType(ProfileAvatar)).avatarRef,
      isNull,
    );
    expect(f.avatar.removes, 0);
    await tester.ensureVisible(find.text('Save profile'));
    await tester.tap(find.text('Save profile'));
    await tester.pumpAndSettle();
    expect(f.avatar.removes, 1);
    expect(f.value.avatarKey, isNull);
  });

  testWidgets(
    'photo processing bounds resolution and produces PNG without source metadata',
    (tester) async {
      await tester.runAsync(() async {
        final result = await resizeProfilePhoto(
          await _png(width: 1600, height: 800),
        );
        final codec = await ui.instantiateImageCodec(result);
        final image = (await codec.getNextFrame()).image;
        expect(image.width, 512);
        expect(image.height, 256);
        expect(result.length, lessThan(2097152));
        expect(result.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
        image.dispose();
        codec.dispose();
      });
    },
  );
}

Future<Uint8List> _png({int width = 2, int height = 2}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawColor(Colors.blue, BlendMode.src);
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

class _Firebase implements FirebaseAuthGateway {
  final refreshes = <bool>[];
  @override
  Future<String> getIdToken({bool forceRefresh = false}) async {
    refreshes.add(forceRefresh);
    return 'fixture-token';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Transfer implements AdminArtworkUploadClient {
  final done = Completer<void>();
  int calls = 0;
  @override
  Future<void> upload({
    required PickedAdminArtwork artwork,
    required Uri uploadUrl,
    required Map<String, String> headers,
    required void Function(double) onProgress,
  }) {
    calls++;
    expect(headers, {'content-type': 'image/png'});
    return done.future;
  }
}

class _AvatarRepository implements ProfileAvatarRepository {
  void Function(ViewingProfile)? confirmed;
  var pending = Completer<ViewingProfile>();
  int calls = 0;
  int removes = 0;
  @override
  Future<ViewingProfile> upload(Uint8List bytes) {
    calls++;
    return pending.future.then((profile) {
      confirmed?.call(profile);
      return profile;
    });
  }

  @override
  Future<ViewingProfile> remove() async {
    removes++;
    confirmed?.call(original);
    return original;
  }
}

class _ProfileRepository implements ViewingProfileRepository {
  ViewingProfile current = original;
  Future<ViewingProfile>? pending;
  AuthApiException? failure;
  int gets = 0;
  @override
  Future<ViewingProfile> get() async {
    gets++;
    if (failure != null) throw failure!;
    return pending ?? current;
  }

  @override
  Future<ViewingProfile> create({required String name}) async => current;
  @override
  Future<ViewingProfile> update({required String name, String? bio}) async =>
      current = ViewingProfile(
        id: current.id,
        publicProfileId: current.publicProfileId,
        name: name,
        bio: bio,
        avatarKey: current.avatarKey,
      );
}

class _Auth extends AuthController {
  _Auth(this.initial);
  final AuthState initial;
  int revalidations = 0;
  @override
  Future<void> revalidateOnlineSession() async {
    revalidations++;
    setAuth(auth);
  }

  @override
  Future<AuthState> build() async => initial;
  @override
  Future<void> signOut() async => setAuth(const AuthState.unauthenticated());
  void setAuth(AuthState value) => state = AsyncData(value);
}

class _Cache implements OfflineSessionCache {
  _Cache(this.snapshot);
  OfflineSessionSnapshot? snapshot;
  @override
  Future<OfflineSessionSnapshot?> read() async => snapshot;
  @override
  Future<void> clear() async => snapshot = null;
  @override
  Future<void> saveProfile({
    required String firebaseUid,
    required ViewingProfile profile,
  }) async {
    if (snapshot?.firebaseUid == firebaseUid) {
      snapshot = snapshot!.copyWith(profile: profile);
    }
  }

  @override
  Future<void> saveIdentity({
    required String firebaseUid,
    required AuthUser user,
  }) async {}
}

class _Network implements ConnectivityStatusGateway {
  final changes = StreamController<bool>.broadcast();
  @override
  Future<bool> isOnline() async => true;
  @override
  Stream<bool> watch() => changes.stream;
}

class _PublicRepository implements PublicProfileRepository {
  final calls = <String, int>{};
  @override
  Future<PublicProfile> get(String publicProfileId) async {
    calls.update(publicProfileId, (v) => v + 1, ifAbsent: () => 1);
    return PublicProfile(
      publicProfileId: publicProfileId,
      displayName: 'Viewer',
      isViewer: true,
    );
  }
}

class _Picker implements ProfilePhotoPicker {
  _Picker(this.bytes);
  final Uint8List bytes;
  @override
  Future<Uint8List?> pick() async => bytes;
}

class _Fixture {
  _Fixture({
    ViewingProfile? cached,
    bool offline = false,
    PublicProfileRepository? public,
    ProfilePhotoPicker? picker,
  }) {
    avatar.confirmed = (profile) => repository.current = profile;
    cache = _Cache(
      OfflineSessionSnapshot(
        firebaseUid: 'fixture-owner',
        user: user,
        profile: cached,
      ),
    );
    authController = _Auth(
      offline
          ? const AuthState.authenticated(
              user,
              firebaseUid: 'fixture-owner',
              isOffline: true,
            )
          : auth,
    );
    container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => authController),
        viewingProfileRepositoryProvider.overrideWithValue(repository),
        profileAvatarRepositoryProvider.overrideWithValue(avatar),
        offlineSessionCacheProvider.overrideWithValue(cache),
        connectivityStatusGatewayProvider.overrideWithValue(network),
        publicProfileRepositoryProvider.overrideWithValue(
          public ?? _PublicRepository(),
        ),
        profilePhotoPickerProvider.overrideWithValue(
          picker ?? _Picker(Uint8List(0)),
        ),
      ],
    );
  }
  final repository = _ProfileRepository();
  final network = _Network();
  final avatar = _AvatarRepository();
  late final _Cache cache;
  late final _Auth authController;
  late final ProviderContainer container;
  Future<ViewingProfile> load() =>
      container.read(viewingProfileControllerProvider.future);
  ViewingProfileController get controller =>
      container.read(viewingProfileControllerProvider.notifier);
  ViewingProfile get value =>
      container.read(viewingProfileControllerProvider).requireValue;
}
