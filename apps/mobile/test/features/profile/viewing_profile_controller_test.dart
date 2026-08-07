import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/auth/application/auth_controller.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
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

class _FakeProfileRepository implements ViewingProfileRepository {
  _FakeProfileRepository({this.existing, this.notFound = false});

  ViewingProfile? existing;
  final bool notFound;
  final createdNames = <String>[];

  @override
  Future<ViewingProfile> get() async {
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
  Future<ViewingProfile> update({required String name}) async {
    return existing = ViewingProfile(id: existing!.id, name: name);
  }
}
