import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/chat_requests/application/chat_request_controller.dart';
import '../chat_requests/chat_request_test_repository.dart';
import 'package:toby_tv/features/profile/application/public_profile_controller.dart';
import 'package:toby_tv/features/profile/data/public_profile_repository.dart';
import 'package:toby_tv/features/profile/domain/public_profile.dart';
import 'package:toby_tv/features/profile/presentation/public_profile_screen.dart';
import 'package:toby_tv/features/profile_blocks/application/profile_block_controller.dart';

void main() {
  testWidgets('renders a safe public profile and self state', (tester) async {
    final repository = _FakePublicProfileRepository(
      onGet: (_) async => const PublicProfile(
        publicProfileId: 'public-a',
        displayName: 'Amina',
        avatarRef: null,
        bio: 'Film night regular.',
        isViewer: true,
      ),
    );

    await _pump(tester, repository, 'public-a');
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('public-profile-loaded')), findsOneWidget);
    expect(find.text('Amina'), findsWidgets);
    expect(find.text('Film night regular.'), findsOneWidget);
    expect(find.byKey(const ValueKey('public-profile-self')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('profile-avatar-initials')),
      findsOneWidget,
    );
  });

  testWidgets('shows unavailable profile without leaking a reason', (
    tester,
  ) async {
    final repository = _FakePublicProfileRepository(
      onGet: (_) async => throw const AuthApiException(
        code: 'PUBLIC_PROFILE_NOT_AVAILABLE',
        message: 'This profile is unavailable.',
        statusCode: 404,
      ),
    );

    await _pump(tester, repository, 'missing');
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('public-profile-unavailable')),
      findsOneWidget,
    );
    expect(find.text('This profile is unavailable.'), findsOneWidget);
    expect(find.textContaining('disabled'), findsNothing);
  });

  testWidgets('network error offers Retry and recovers', (tester) async {
    var attempts = 0;
    final repository = _FakePublicProfileRepository(
      onGet: (_) async {
        attempts++;
        if (attempts == 1) {
          throw const AuthApiException(
            code: 'NETWORK_ERROR',
            message: 'Unable to connect.',
          );
        }
        return const PublicProfile(
          publicProfileId: 'public-a',
          displayName: 'Recovered',
          isViewer: false,
        );
      },
    );

    await _pump(tester, repository, 'public-a');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('public-profile-error')), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Recovered'), findsWidgets);
    expect(attempts, 2);
  });

  test(
    'same profile requests deduplicate while different IDs stay isolated',
    () async {
      final gates = <String, Completer<PublicProfile>>{
        'a': Completer<PublicProfile>(),
        'b': Completer<PublicProfile>(),
      };
      final repository = _FakePublicProfileRepository(
        onGet: (id) => gates[id]!.future,
      );
      final container = ProviderContainer(
        overrides: [
          publicProfileRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);

      final firstA = container.read(publicProfileProvider('a').future);
      final secondA = container.read(publicProfileProvider('a').future);
      final profileB = container.read(publicProfileProvider('b').future);
      expect(repository.calls, ['a', 'b']);

      gates['b']!.complete(
        const PublicProfile(
          publicProfileId: 'b',
          displayName: 'Viewer B',
          isViewer: false,
        ),
      );
      expect((await profileB).displayName, 'Viewer B');
      gates['a']!.complete(
        const PublicProfile(
          publicProfileId: 'a',
          displayName: 'Viewer A',
          isViewer: false,
        ),
      );
      expect(await firstA, same(await secondA));
      expect(
        container.read(publicProfileProvider('b')).value?.displayName,
        'Viewer B',
      );
    },
  );
}

Future<void> _pump(
  WidgetTester tester,
  PublicProfileRepository repository,
  String publicProfileId,
) => tester.pumpWidget(
  ProviderScope(
    overrides: [
      publicProfileRepositoryProvider.overrideWithValue(repository),
      chatRequestsOwnerProvider.overrideWithValue('fixture-owner'),
      chatRequestRepositoryProvider.overrideWithValue(FakeChatRequests()),
      profileBlocksOwnerProvider.overrideWithValue(null),
    ],
    child: MaterialApp(
      theme: AppTheme.dark,
      home: PublicProfileScreen(publicProfileId: publicProfileId),
    ),
  ),
);

class _FakePublicProfileRepository implements PublicProfileRepository {
  _FakePublicProfileRepository({required this.onGet});

  final Future<PublicProfile> Function(String id) onGet;
  final calls = <String>[];

  @override
  Future<PublicProfile> get(String publicProfileId) {
    calls.add(publicProfileId);
    return onGet(publicProfileId);
  }
}
