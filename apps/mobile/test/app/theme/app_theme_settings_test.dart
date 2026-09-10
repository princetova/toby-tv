import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:toby_tv/app/app.dart';
import 'package:toby_tv/app/navigation/app_router.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/product/application/app_settings_controller.dart';
import 'package:toby_tv/features/product/application/local_preferences.dart';
import 'package:toby_tv/features/profile/presentation/app_settings_screen.dart';

class _MemoryPreferences implements LocalPreferenceStore {
  _MemoryPreferences([Map<String, Object>? initial]) {
    if (initial != null) values.addAll(initial);
  }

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

class _SettingsHarness extends ConsumerWidget {
  const _SettingsHarness({
    required this.onSignOut,
    this.textScaler = TextScaler.noScaling,
  });

  final VoidCallback onSignOut;
  final TextScaler textScaler;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preference = ref.watch(appSettingsProvider).value?.themePreference;
    final themeMode = switch (preference) {
      AppThemePreference.light => ThemeMode.light,
      AppThemePreference.dark => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    return MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: textScaler),
        child: child!,
      ),
      home: AppSettingsScreen(onSignOut: onSignOut),
    );
  }
}

ProviderScope _settingsApp(
  LocalPreferenceStore preferences, {
  VoidCallback? onSignOut,
  TextScaler textScaler = TextScaler.noScaling,
}) => ProviderScope(
  overrides: [localPreferenceStoreProvider.overrideWithValue(preferences)],
  child: _SettingsHarness(
    onSignOut: onSignOut ?? () {},
    textScaler: textScaler,
  ),
);

void main() {
  test('System is the safe default without a saved theme', () async {
    final store = _MemoryPreferences();
    final container = ProviderContainer(
      overrides: [localPreferenceStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);

    final settings = await container.read(appSettingsProvider.future);

    expect(settings.themePreference, AppThemePreference.system);
    expect(store.values.containsKey('settings.theme'), isFalse);
  });

  test(
    'theme survives recreation without changing existing preferences',
    () async {
      final store = _MemoryPreferences({
        'settings.autoplay': false,
        'settings.notifications': false,
        'settings.videoQuality': VideoQualityPreference.highest.name,
        'settings.textPreference': TextPreference.large.name,
      });
      final first = ProviderContainer(
        overrides: [localPreferenceStoreProvider.overrideWithValue(store)],
      );
      final initial = await first.read(appSettingsProvider.future);
      expect(initial.themePreference, AppThemePreference.system);

      await first
          .read(appSettingsProvider.notifier)
          .setThemePreference(AppThemePreference.light);
      expect(first.read(appSettingsProvider).value?.autoplay, isFalse);
      expect(first.read(appSettingsProvider).value?.notifications, isFalse);
      expect(
        first.read(appSettingsProvider).value?.videoQuality,
        VideoQualityPreference.highest,
      );
      expect(
        first.read(appSettingsProvider).value?.textPreference,
        TextPreference.large,
      );
      first.dispose();

      final second = ProviderContainer(
        overrides: [localPreferenceStoreProvider.overrideWithValue(store)],
      );
      addTearDown(second.dispose);
      final restored = await second.read(appSettingsProvider.future);

      expect(restored.themePreference, AppThemePreference.light);
      expect(restored.autoplay, isFalse);
      expect(restored.notifications, isFalse);
      expect(restored.videoQuality, VideoQualityPreference.highest);
      expect(restored.textPreference, TextPreference.large);
    },
  );

  testWidgets('Light and Dark selections update the application theme', (
    tester,
  ) async {
    final store = _MemoryPreferences();
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_settingsApp(store));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('theme-light')));
    await tester.pumpAndSettle();
    expect(store.values['settings.theme'], 'light');
    expect(
      Theme.of(tester.element(find.byType(AppSettingsScreen))).brightness,
      Brightness.light,
    );
    expect(
      tester
          .widget<Scaffold>(
            find.byKey(const ValueKey('app-settings-theme-surface')),
          )
          .backgroundColor,
      AppTheme.light.extension<TobySemanticColors>()!.pageBackground,
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Light theme')),
      matchesSemantics(
        label: 'Light theme',
        isButton: true,
        isFocusable: true,
        isSelected: true,
        hasSelectedState: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );

    await tester.tap(find.byKey(const ValueKey('theme-dark')));
    await tester.pumpAndSettle();
    expect(store.values['settings.theme'], 'dark');
    expect(
      Theme.of(tester.element(find.byType(AppSettingsScreen))).brightness,
      Brightness.dark,
    );
    expect(
      tester
          .widget<Scaffold>(
            find.byKey(const ValueKey('app-settings-theme-surface')),
          )
          .backgroundColor,
      AppTheme.dark.extension<TobySemanticColors>()!.pageBackground,
    );
    semantics.dispose();
  });

  testWidgets('TobyTvApp passes theme modes to MaterialApp.router', (
    tester,
  ) async {
    final store = _MemoryPreferences();
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const SizedBox(key: ValueKey('theme-probe')),
        ),
      ],
    );
    addTearDown(router.dispose);
    final container = ProviderContainer(
      overrides: [
        localPreferenceStoreProvider.overrideWithValue(store),
        appRouterProvider.overrideWithValue(router),
      ],
    );
    addTearDown(container.dispose);
    await container.read(appSettingsProvider.future);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const TobyTvApp()),
    );
    await tester.pump();
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.system,
    );

    await container
        .read(appSettingsProvider.notifier)
        .setThemePreference(AppThemePreference.light);
    await tester.pump();
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.light,
    );

    await container
        .read(appSettingsProvider.notifier)
        .setThemePreference(AppThemePreference.dark);
    await tester.pump();
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
  });

  testWidgets('global system bars follow the resolved light and dark theme', (
    tester,
  ) async {
    final store = _MemoryPreferences({'settings.theme': 'light'});
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => const Scaffold())],
    );
    addTearDown(router.dispose);
    final container = ProviderContainer(
      overrides: [
        localPreferenceStoreProvider.overrideWithValue(store),
        appRouterProvider.overrideWithValue(router),
      ],
    );
    addTearDown(container.dispose);
    await container.read(appSettingsProvider.future);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const TobyTvApp()),
    );
    await tester.pumpAndSettle();

    SystemUiOverlayStyle style() => tester
        .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.byKey(const ValueKey('app-system-ui-overlay')),
        )
        .value;

    expect(
      style().systemNavigationBarColor,
      AppTheme.light.extension<TobySemanticColors>()!.pageBackground,
    );
    expect(style().systemNavigationBarIconBrightness, Brightness.dark);
    expect(style().statusBarIconBrightness, Brightness.dark);
    expect(style().systemNavigationBarContrastEnforced, isFalse);

    await container
        .read(appSettingsProvider.notifier)
        .setThemePreference(AppThemePreference.dark);
    await tester.pumpAndSettle();

    expect(
      style().systemNavigationBarColor,
      AppTheme.dark.extension<TobySemanticColors>()!.pageBackground,
    );
    expect(style().systemNavigationBarIconBrightness, Brightness.light);
    expect(style().statusBarIconBrightness, Brightness.light);
    expect(style().systemNavigationBarContrastEnforced, isFalse);
  });

  testWidgets('System mode responds to platform brightness changes', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpWidget(_settingsApp(_MemoryPreferences()));
    await tester.pumpAndSettle();

    expect(
      Theme.of(tester.element(find.byType(AppSettingsScreen))).brightness,
      Brightness.light,
    );

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();

    expect(
      Theme.of(tester.element(find.byType(AppSettingsScreen))).brightness,
      Brightness.dark,
    );
  });

  for (final size in [const Size(393, 852), const Size(430, 932)]) {
    testWidgets('$size renders App Settings at 200% text without overflow', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        _settingsApp(
          _MemoryPreferences(),
          textScaler: const TextScaler.linear(2),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('app-settings-theme-selector')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Sign Out still invokes the existing authentication callback', (
    tester,
  ) async {
    var signedOut = false;
    await tester.pumpWidget(
      _settingsApp(_MemoryPreferences(), onSignOut: () => signedOut = true),
    );
    await tester.pumpAndSettle();

    final signOut = find.byKey(const ValueKey('app-settings-sign-out'));
    await tester.scrollUntilVisible(signOut, 360);
    await tester.tap(signOut);

    expect(signedOut, isTrue);
  });
}
