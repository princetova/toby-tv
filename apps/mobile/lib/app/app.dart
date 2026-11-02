import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/product/application/app_settings_controller.dart';
import '../features/notifications/application/push_notification_coordinator.dart';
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

    return PushNotificationCoordinator(
      child: MaterialApp.router(
        title: 'TOBY TV',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: themeMode,
        routerConfig: router,
        builder: (context, child) {
          Widget content = child ?? const SizedBox.shrink();
          if (textPreference != null &&
              textPreference != TextPreference.system) {
            final systemScale = MediaQuery.textScalerOf(context).scale(1);
            final minimumScale = textPreference == TextPreference.large
                ? 1.3
                : 1.15;
            content = MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(
                  math.max(systemScale, minimumScale),
                ),
              ),
              child: content,
            );
          }
          final theme = Theme.of(context);
          return AnnotatedRegion<SystemUiOverlayStyle>(
            key: const ValueKey('app-system-ui-overlay'),
            value: tobySystemUiOverlayStyle(theme),
            child: ColoredBox(
              color: theme.scaffoldBackgroundColor,
              child: content,
            ),
          );
        },
      ),
    );
  }
}

SystemUiOverlayStyle tobySystemUiOverlayStyle(ThemeData theme) {
  final isDark = theme.brightness == Brightness.dark;
  final background =
      theme.extension<TobySemanticColors>()?.pageBackground ??
      theme.scaffoldBackgroundColor;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
    statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
    systemStatusBarContrastEnforced: false,
    systemNavigationBarColor: background,
    systemNavigationBarDividerColor: background,
    systemNavigationBarIconBrightness: isDark
        ? Brightness.light
        : Brightness.dark,
    systemNavigationBarContrastEnforced: false,
  );
}
