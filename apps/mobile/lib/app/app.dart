import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/product/application/app_settings_controller.dart';
import 'navigation/app_router.dart';
import 'theme/app_theme.dart';

class TobyTvApp extends ConsumerWidget {
  const TobyTvApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final settings = ref.watch(appSettingsProvider).value;
    final textPreference = settings?.textPreference;
    final themeMode = switch (settings?.themePreference) {
      AppThemePreference.light => ThemeMode.light,
      AppThemePreference.dark => ThemeMode.dark,
      _ => ThemeMode.system,
    };

    return MaterialApp.router(
      title: 'TOBY TV',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        if (child == null ||
            textPreference == null ||
            textPreference == TextPreference.system) {
          return child ?? const SizedBox.shrink();
        }
        final systemScale = MediaQuery.textScalerOf(context).scale(1);
        final minimumScale = textPreference == TextPreference.large
            ? 1.3
            : 1.15;
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(math.max(systemScale, minimumScale)),
          ),
          child: child,
        );
      },
    );
  }
}
