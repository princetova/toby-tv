import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/blind_box/application/blind_box_controller.dart';
import 'package:toby_tv/features/blind_box/data/blind_box_repository.dart';
import 'package:toby_tv/features/blind_box/domain/blind_box_models.dart';
import 'package:toby_tv/features/blind_box/presentation/blind_box_screen.dart';
import 'package:toby_tv/features/discovery/application/discovery_controller.dart';
import 'package:toby_tv/features/discovery/presentation/home_screen.dart';
import 'package:toby_tv/features/notifications/application/notification_controller.dart';
import 'package:toby_tv/features/notifications/data/notification_repository.dart';
import 'package:toby_tv/features/notifications/domain/notification_models.dart';
import 'package:toby_tv/features/product/application/local_preferences.dart';
import 'package:toby_tv/features/profile/domain/viewing_profile.dart';

import '../discovery/discovery_test_repository.dart';

void main() {
  for (final theme in <(String, ThemeData)>[
    ('dark', AppTheme.dark),
    ('light', AppTheme.light),
  ]) {
    testWidgets('mood group is centered in the ${theme.$1} usable body', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(_app(_FakeBlindBoxRepository(), theme: theme.$2));
      await tester.pumpAndSettle();

      final body = tester.getRect(find.byKey(const ValueKey('blind-box-body')));
      final group = tester.getRect(
        find.byKey(const ValueKey('blind-box-mood-group')),
      );
      expect((body.center.dy - group.center.dy).abs(), lessThan(1));
    });
  }

  testWidgets('small screen and large text scroll without overflowing', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 480);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      _app(_FakeBlindBoxRepository(), textScaler: const TextScaler.linear(2)),
    );
    await tester.pumpAndSettle();

    final surprise = find.byKey(const ValueKey('blind-box-mood-SURPRISE'));
    await tester.ensureVisible(surprise);
    await tester.pumpAndSettle();
    expect(surprise, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home exposes Blind Box beside the notification bell', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          homeDiscoveryOwnerProvider.overrideWithValue('account-a'),
          discoveryRepositoryProvider.overrideWithValue(
            FakeDiscoveryRepository(titles: const [testDiscoveryMovie]),
          ),
          localPreferenceStoreProvider.overrideWithValue(_MemoryPreferences()),
          notificationRepositoryProvider.overrideWithValue(
            _FakeNotificationRepository(),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const HomeScreen(
            profile: ViewingProfile(id: 'profile-a', name: 'A'),
            onShowMyList: _noop,
            onShowContinueWatching: _noop,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('home-notification-bell')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('home-blind-box')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('home-blind-box')));
    await tester.pumpAndSettle();
    expect(find.text('Blind Box'), findsOneWidget);
    expect(find.byKey(const ValueKey('blind-box-moods')), findsOneWidget);
  });

  testWidgets('mood selection shows loading then a cinematic reveal', (
    tester,
  ) async {
    final gate = Completer<BlindBoxPick>();
    final repository = _FakeBlindBoxRepository(gates: [gate]);
    await tester.pumpWidget(_app(repository));

    await tester.tap(find.byKey(const ValueKey('blind-box-mood-MIND_BENDING')));
    await tester.pump();
    expect(find.byKey(const ValueKey('blind-box-loading')), findsOneWidget);

    gate.complete(
      const BlindBoxPick(
        mood: BlindBoxMood.mindBending,
        item: testDiscoveryMovie,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(
        const ValueKey('blind-box-reveal-10000000-0000-4000-8000-000000000001'),
      ),
      findsOneWidget,
    );
    expect(find.text('BIG BUCK BUNNY'), findsOneWidget);
    expect(find.text('Animation • 10m'), findsOneWidget);
  });

  testWidgets('reveal composition is centered in the usable phone body', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final repository = _FakeBlindBoxRepository(
      responses: const [
        BlindBoxPick(mood: BlindBoxMood.funny, item: testDiscoveryMovie),
      ],
    );
    await tester.pumpWidget(_app(repository));
    await tester.tap(find.byKey(const ValueKey('blind-box-mood-FUNNY')));
    await tester.pumpAndSettle();

    final body = tester.getRect(find.byKey(const ValueKey('blind-box-body')));
    final group = tester.getRect(
      find.byKey(const ValueKey('blind-box-reveal-group')),
    );
    final play = tester.getRect(find.byKey(const ValueKey('blind-box-play')));
    expect((body.center.dx - group.center.dx).abs(), lessThan(1));
    expect((body.center.dy - group.center.dy).abs(), lessThan(1));
    expect((group.center.dx - play.center.dx).abs(), lessThan(1));
    expect(group.width, lessThanOrEqualTo(420));
  });

  testWidgets('reveal remains scroll-safe on a small large-text screen', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 480);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final repository = _FakeBlindBoxRepository(
      responses: const [
        BlindBoxPick(mood: BlindBoxMood.romantic, item: testDiscoveryMovie),
      ],
    );
    await tester.pumpWidget(
      _app(repository, textScaler: const TextScaler.linear(2)),
    );
    final romantic = find.byKey(const ValueKey('blind-box-mood-ROMANTIC'));
    await tester.ensureVisible(romantic);
    await tester.pumpAndSettle();
    await tester.tap(romantic);
    await tester.pumpAndSettle();

    final shuffle = find.byKey(const ValueKey('blind-box-shuffle'));
    await tester.ensureVisible(shuffle);
    await tester.pumpAndSettle();
    expect(shuffle, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rapid mood and Shuffle taps share one request', (tester) async {
    final first = Completer<BlindBoxPick>();
    final second = Completer<BlindBoxPick>();
    final repository = _FakeBlindBoxRepository(gates: [first, second]);
    await tester.pumpWidget(_app(repository));

    final funny = find.byKey(const ValueKey('blind-box-mood-FUNNY'));
    await tester.tap(funny);
    await tester.tap(funny);
    await tester.pump();
    expect(repository.calls, [BlindBoxMood.funny]);

    first.complete(
      const BlindBoxPick(mood: BlindBoxMood.funny, item: testDiscoveryMovie),
    );
    await tester.pumpAndSettle();
    final shuffle = find.byKey(const ValueKey('blind-box-shuffle'));
    await tester.ensureVisible(shuffle);
    await tester.tap(shuffle);
    await tester.tap(shuffle);
    await tester.pump();
    expect(repository.calls, [BlindBoxMood.funny, BlindBoxMood.funny]);

    second.complete(
      const BlindBoxPick(mood: BlindBoxMood.funny, item: testDiscoveryMovie),
    );
    await tester.pumpAndSettle();
  });

  testWidgets('empty box offers another mood and Surprise me', (tester) async {
    final repository = _FakeBlindBoxRepository(
      responses: const [BlindBoxPick(mood: BlindBoxMood.scary)],
    );
    await tester.pumpWidget(_app(repository));

    await tester.tap(find.byKey(const ValueKey('blind-box-mood-SCARY')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('blind-box-empty')), findsOneWidget);
    expect(find.text('Nothing in this box right now.'), findsOneWidget);

    await tester.tap(find.text('Choose another mood'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('blind-box-moods')), findsOneWidget);
  });

  testWidgets('Play and Details use the supplied existing-path actions', (
    tester,
  ) async {
    final repository = _FakeBlindBoxRepository(
      responses: const [
        BlindBoxPick(mood: BlindBoxMood.surprise, item: testDiscoveryMovie),
      ],
    );
    var playCalls = 0;
    var detailCalls = 0;
    await tester.pumpWidget(
      _app(
        repository,
        onPlay: (_) async => playCalls++,
        onDetails: (_) async => detailCalls++,
      ),
    );

    await tester.tap(find.byKey(const ValueKey('blind-box-mood-SURPRISE')));
    await tester.pumpAndSettle();
    final play = find.byKey(const ValueKey('blind-box-play'));
    final details = find.byKey(const ValueKey('blind-box-details'));
    await tester.ensureVisible(play);
    await tester.tap(play);
    await tester.ensureVisible(details);
    await tester.tap(details);
    await tester.pump();
    expect(playCalls, 1);
    expect(detailCalls, 1);
  });

  testWidgets('errors retry with the selected mood', (tester) async {
    final repository = _FakeBlindBoxRepository(
      errors: [StateError('offline')],
      responses: const [
        BlindBoxPick(mood: BlindBoxMood.chill, item: testDiscoveryMovie),
      ],
    );
    await tester.pumpWidget(_app(repository));

    await tester.tap(find.byKey(const ValueKey('blind-box-mood-CHILL')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('blind-box-error')), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('BIG BUCK BUNNY'), findsOneWidget);
    expect(repository.calls, [BlindBoxMood.chill, BlindBoxMood.chill]);
  });

  testWidgets('profile switch cannot receive the previous profile response', (
    tester,
  ) async {
    final gate = Completer<BlindBoxPick>();
    final repository = _FakeBlindBoxRepository(gates: [gate]);
    final container = ProviderContainer(
      overrides: [blindBoxRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(_appWithContainer(container, 'profile-a'));
    await tester.tap(find.byKey(const ValueKey('blind-box-mood-INTENSE')));
    await tester.pump();
    await tester.pumpWidget(_appWithContainer(container, 'profile-b'));
    await tester.pump();

    gate.complete(
      const BlindBoxPick(mood: BlindBoxMood.intense, item: testDiscoveryMovie),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('blind-box-moods')), findsOneWidget);
    expect(find.text('BIG BUCK BUNNY'), findsNothing);
  });
}

void _noop() {}

Widget _app(
  BlindBoxRepository repository, {
  BlindBoxTitleAction? onPlay,
  BlindBoxTitleAction? onDetails,
  ThemeData? theme,
  TextScaler textScaler = TextScaler.noScaling,
}) => ProviderScope(
  overrides: [blindBoxRepositoryProvider.overrideWithValue(repository)],
  child: MaterialApp(
    theme: theme ?? AppTheme.dark,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: textScaler),
      child: child!,
    ),
    home: BlindBoxScreen(
      profileId: 'profile-a',
      onPlay: onPlay,
      onViewDetails: onDetails,
    ),
  ),
);

Widget _appWithContainer(ProviderContainer container, String profileId) =>
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.dark,
        home: BlindBoxScreen(profileId: profileId),
      ),
    );

class _FakeBlindBoxRepository implements BlindBoxRepository {
  _FakeBlindBoxRepository({
    this.responses = const [],
    this.errors = const [],
    this.gates = const [],
  });

  final List<BlindBoxPick> responses;
  final List<Object> errors;
  final List<Completer<BlindBoxPick>> gates;
  final List<BlindBoxMood> calls = [];

  @override
  Future<BlindBoxPick> pick(BlindBoxMood mood) async {
    final index = calls.length;
    calls.add(mood);
    if (index < errors.length) throw errors[index];
    final responseIndex = index - errors.length;
    if (responseIndex < gates.length) return gates[responseIndex].future;
    return responses[responseIndex - gates.length];
  }
}

class _FakeNotificationRepository implements NotificationRepository {
  @override
  Future<NotificationPage> list({String? cursor}) async =>
      const NotificationPage(items: []);

  @override
  Future<void> markAllRead() async {}

  @override
  Future<void> markRead(String id) async {}

  @override
  Future<void> publishAnnouncement(String title, String message) async {}

  @override
  Future<int> unreadCount() async => 0;
}

class _MemoryPreferences implements LocalPreferenceStore {
  final _values = <String, Object>{};

  @override
  Future<bool?> getBool(String key) async => _values[key] as bool?;

  @override
  Future<String?> getString(String key) async => _values[key] as String?;

  @override
  Future<Set<String>> getStringSet(String key) async =>
      (_values[key] as Set<String>?) ?? const <String>{};

  @override
  Future<void> setBool(String key, bool value) async => _values[key] = value;

  @override
  Future<void> setString(String key, String value) async =>
      _values[key] = value;

  @override
  Future<void> setStringSet(String key, Set<String> value) async =>
      _values[key] = Set<String>.of(value);
}
