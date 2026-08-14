import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/product/application/coming_soon_controller.dart';
import 'package:toby_tv/features/product/application/local_preferences.dart';
import 'package:toby_tv/features/profile/presentation/app_settings_screen.dart';
import 'package:toby_tv/features/profile/presentation/coming_soon_screen.dart';
import 'package:toby_tv/features/profile/presentation/downloads_screen.dart';
import 'package:toby_tv/features/profile/presentation/help_support_screen.dart';

class _MemoryPreferences implements LocalPreferenceStore {
  final values = <String, Object>{};
  @override
  Future<bool?> getBool(String key) async => values[key] as bool?;
  @override
  Future<String?> getString(String key) async => values[key] as String?;
  @override
  Future<Set<String>> getStringSet(String key) async {
    final value = values[key];
    return value is Set<String> ? {...value} : <String>{};
  }

  @override
  Future<void> setBool(String key, bool value) async => values[key] = value;
  @override
  Future<void> setString(String key, String value) async => values[key] = value;
  @override
  Future<void> setStringSet(String key, Set<String> value) async =>
      values[key] = {...value};
}

class _UpcomingSource implements UpcomingTitleSource {
  @override
  Future<List<UpcomingTitle>> load() async => const [
    UpcomingTitle(
      id: 'demo',
      title: 'Demo Premiere',
      status: 'Planned',
      releaseLabel: 'Coming later',
      summary: 'Fictional development content.',
    ),
  ];
}

Widget _app(
  Widget child, {
  LocalPreferenceStore? preferences,
  UpcomingTitleSource? upcoming,
}) => ProviderScope(
  overrides: [
    if (preferences != null)
      localPreferenceStoreProvider.overrideWithValue(preferences),
    if (upcoming != null)
      upcomingTitleSourceProvider.overrideWithValue(upcoming),
  ],
  child: MaterialApp(theme: ThemeData.dark(), home: child),
);

void main() {
  testWidgets('Coming Soon saves reminder preference locally', (tester) async {
    final preferences = _MemoryPreferences();
    await tester.pumpWidget(
      _app(
        const ComingSoonScreen(),
        preferences: preferences,
        upcoming: _UpcomingSource(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Demo Premiere'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(preferences.values['comingSoon.reminders'], {'demo'});
  });

  testWidgets(
    'App Settings persists preferences and keeps sign out functional',
    (tester) async {
      final preferences = _MemoryPreferences();
      var signedOut = false;
      await tester.pumpWidget(
        _app(
          AppSettingsScreen(onSignOut: () => signedOut = true),
          preferences: preferences,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(preferences.values['settings.autoplay'], false);
      await tester.tap(find.text('Sign Out'));
      expect(signedOut, isTrue);
    },
  );

  testWidgets('Downloads exposes honest failure, retry and delete states', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const DownloadsScreen(
          items: [
            DownloadViewItem(
              title: 'Development download',
              progress: .4,
              status: DownloadStatus.failed,
            ),
          ],
        ),
      ),
    );

    expect(find.textContaining('not enabled'), findsOneWidget);
    expect(find.text('Download failed'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.text('Downloading 0%'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Remove download?'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('No downloaded titles'), findsOneWidget);
  });

  testWidgets(
    'Help offers honest account, playback, download and verification guidance',
    (tester) async {
      await tester.pumpWidget(_app(const HelpSupportScreen()));
      for (final label in [
        'Account and sign-in',
        'Playback',
        'Downloads',
        'Email verification',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.textContaining('has not been published'), findsOneWidget);
    },
  );
}
