import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/auth/application/auth_controller.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/product/application/offline_session_cache.dart';
import 'package:toby_tv/features/profile/application/viewing_profile_controller.dart';
import 'package:toby_tv/features/profile/data/viewing_profile_repository.dart';
import 'package:toby_tv/features/profile/domain/viewing_profile.dart';

const user = AuthUser(
  id: 'user-1',
  displayName: 'Toby Viewer',
  email: 'viewer@example.com',
);

void main() {
  test('loads the Firebase-owned viewing profile', () async {
    final repository = _FakeProfileRepository(
      existing: const ViewingProfile(id: 'profile-1', name: 'Toby Viewer'),
    );
    final container = _container(repository);
    addTearDown(container.dispose);

    final profile = await container.read(
      viewingProfileControllerProvider.future,
    );
    expect(profile.id, 'profile-1');
    expect(repository.createdNames, isEmpty);
  });

  test(
    'creates the only profile when an authenticated account has none',
    () async {
      final repository = _FakeProfileRepository(notFound: true);
      final container = _container(repository);
      addTearDown(container.dispose);

      final profile = await container.read(
        viewingProfileControllerProvider.future,
      );
      expect(profile.name, 'Toby Viewer');
      expect(repository.createdNames, ['Toby Viewer']);
    },
  );

  test('updates and publishes the sole profile name', () async {
    final repository = _FakeProfileRepository(
      existing: const ViewingProfile(id: 'profile-1', name: 'Original'),
    );
    final container = _container(repository);
    addTearDown(container.dispose);
    await container.read(viewingProfileControllerProvider.future);

    await container
        .read(viewingProfileControllerProvider.notifier)
        .updateName(' Updated ');
    expect(
      container.read(viewingProfileControllerProvider).value?.name,
      'Updated',
    );
  });

  test(
    'offline startup restores profile without a repository request',
    () async {
      final repository = _FakeProfileRepository(
        error: const AuthApiException(
          code: 'NETWORK_ERROR',
          message: 'Unexpected network request.',
        ),
      );
      final cache = _MemoryOfflineSessionCache(
        const OfflineSessionSnapshot(
          firebaseUid: 'firebase-user-1',
          user: user,
          profile: ViewingProfile(id: 'profile-1', name: 'Toby Viewer'),
        ),
      );
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(_OfflineController.new),
          viewingProfileRepositoryProvider.overrideWithValue(repository),
          offlineSessionCacheProvider.overrideWithValue(cache),
        ],
      );
      addTearDown(container.dispose);

      final profile = await container.read(
        viewingProfileControllerProvider.future,
      );

      expect(profile.id, 'profile-1');
      expect(repository.getCalls, 0);
    },
  );

  test(
    'account changes across auth loading discard the previous owner profile',
    () async {
      final repository = _FakeProfileRepository(
        existing: const ViewingProfile(id: 'profile-1', name: 'First Viewer'),
      );
      final auth = _SwitchingAuthController();
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => auth),
          viewingProfileRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);

      expect(
        (await container.read(viewingProfileControllerProvider.future)).id,
        'profile-1',
      );

      final secondProfile = Completer<ViewingProfile>();
      final subscription = container.listen(viewingProfileControllerProvider, (
        _,
        next,
      ) {
        final value = next.value;
        if (value?.id == 'profile-2' && !secondProfile.isCompleted) {
          secondProfile.complete(value);
        }
      });
      addTearDown(subscription.close);

      auth.beginAccountChange();
      repository.existing = const ViewingProfile(
        id: 'profile-2',
        name: 'Second Viewer',
      );
      auth.authenticateSecondOwner();

      expect((await secondProfile.future).name, 'Second Viewer');
      expect(repository.getCalls, 2);
    },
  );

  test('a definitive profile 401 expires the authenticated session', () async {
    final repository = _FakeProfileRepository(
      error: const AuthApiException(
        code: 'AUTH_REQUIRED',
        message: 'Your session has expired.',
        statusCode: 401,
      ),
    );
    final auth = _SwitchingAuthController();
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => auth),
        viewingProfileRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);

    final subscription = container.listen(
      viewingProfileControllerProvider,
      (_, _) {},
      fireImmediately: true,
    );
    addTearDown(subscription.close);

    await auth.signedOut.future;

    expect(auth.signOutCalls, 1);
    expect(
      container.read(authControllerProvider).value?.status,
      AuthStatus.unauthenticated,
    );
  });
}

ProviderContainer _container(_FakeProfileRepository repository) {
  return ProviderContainer(
    overrides: [
      authControllerProvider.overrideWith(_AuthenticatedController.new),
      viewingProfileRepositoryProvider.overrideWithValue(repository),
    ],
  );
}

class _AuthenticatedController extends AuthController {
  @override
  Future<AuthState> build() async => const AuthState.authenticated(user);
}

class _OfflineController extends AuthController {
  @override
  Future<AuthState> build() async => const AuthState.authenticated(
    user,
    firebaseUid: 'firebase-user-1',
    isOffline: true,
  );
}

class _SwitchingAuthController extends AuthController {
  var signOutCalls = 0;
  final signedOut = Completer<void>();

  @override
  Future<AuthState> build() async =>
      const AuthState.authenticated(user, firebaseUid: 'firebase-user-1');

  void beginAccountChange() => state = const AsyncLoading();

  void authenticateSecondOwner() {
    state = const AsyncData(
      AuthState.authenticated(
        AuthUser(
          id: 'user-2',
          displayName: 'Second Viewer',
          email: 'second@example.com',
        ),
        firebaseUid: 'firebase-user-2',
      ),
    );
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    state = const AsyncData(AuthState.unauthenticated());
    if (!signedOut.isCompleted) signedOut.complete();
  }
}

class _FakeProfileRepository implements ViewingProfileRepository {
  _FakeProfileRepository({this.existing, this.notFound = false, this.error});

  ViewingProfile? existing;
  final bool notFound;
  final AuthApiException? error;
  final createdNames = <String>[];
  var getCalls = 0;

  @override
  Future<ViewingProfile> get() async {
    getCalls += 1;
    if (error case final value?) throw value;
    if (notFound) {
      throw const AuthApiException(
        code: 'VIEWING_PROFILE_NOT_FOUND',
        message: 'Create your viewing profile to continue.',
      );
    }
    return existing!;
  }

  @override
  Future<ViewingProfile> create({required String name}) async {
    createdNames.add(name);
    return existing = ViewingProfile(id: 'profile-1', name: name);
  }

  @override
  Future<ViewingProfile> update({required String name, String? bio}) async {
    return existing = ViewingProfile(id: existing!.id, name: name, bio: bio);
  }
}

class _MemoryOfflineSessionCache implements OfflineSessionCache {
  _MemoryOfflineSessionCache(this.snapshot);
  OfflineSessionSnapshot? snapshot;

  @override
  Future<void> clear() async => snapshot = null;

  @override
  Future<OfflineSessionSnapshot?> read() async => snapshot;

  @override
  Future<void> saveIdentity({
    required String firebaseUid,
    required AuthUser user,
  }) async {}

  @override
  Future<void> saveProfile({
    required String firebaseUid,
    required ViewingProfile profile,
  }) async {}
}
