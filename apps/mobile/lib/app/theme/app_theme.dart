import 'package:flutter/material.dart';

import '../../design_system/tokens/app_colors.dart';

@immutable
class TobySemanticColors extends ThemeExtension<TobySemanticColors> {
  const TobySemanticColors({
    required this.pageBackground,
    required this.layeredSurface,
    required this.elevatedSurface,
    required this.glassSurface,
    required this.primaryText,
    required this.secondaryText,
    required this.outline,
    required this.selectedSurface,
    required this.navigationBackground,
    required this.scrim,
    required this.success,
    required this.warning,
    required this.error,
    required this.infoSurface,
  });

  final Color pageBackground;
  final Color layeredSurface;
  final Color elevatedSurface;
  final Color glassSurface;
  final Color primaryText;
  final Color secondaryText;
  final Color outline;
  final Color selectedSurface;
  final Color navigationBackground;
  final Color scrim;
  final Color success;
  final Color warning;
  final Color error;
  final Color infoSurface;

  Color get subduedText => secondaryText;
  Color get subtleBorder => outline;
  Color get destructive => error;

  @override
  TobySemanticColors copyWith({
    Color? pageBackground,
    Color? layeredSurface,
    Color? elevatedSurface,
    Color? glassSurface,
    Color? primaryText,
    Color? secondaryText,
    Color? outline,
    Color? selectedSurface,
    Color? navigationBackground,
    Color? scrim,
    Color? success,
    Color? warning,
    Color? error,
    Color? infoSurface,
  }) => TobySemanticColors(
    pageBackground: pageBackground ?? this.pageBackground,
    layeredSurface: layeredSurface ?? this.layeredSurface,
    elevatedSurface: elevatedSurface ?? this.elevatedSurface,
    glassSurface: glassSurface ?? this.glassSurface,
    primaryText: primaryText ?? this.primaryText,
    secondaryText: secondaryText ?? this.secondaryText,
    outline: outline ?? this.outline,
    selectedSurface: selectedSurface ?? this.selectedSurface,
    navigationBackground: navigationBackground ?? this.navigationBackground,
    scrim: scrim ?? this.scrim,
    success: success ?? this.success,
    warning: warning ?? this.warning,
    error: error ?? this.error,
    infoSurface: infoSurface ?? this.infoSurface,
  );

  @override
  TobySemanticColors lerp(
    covariant ThemeExtension<TobySemanticColors>? other,
    double t,
  ) {
    if (other is! TobySemanticColors) return this;
    return TobySemanticColors(
      pageBackground: Color.lerp(pageBackground, other.pageBackground, t)!,
      layeredSurface: Color.lerp(layeredSurface, other.layeredSurface, t)!,
      elevatedSurface: Color.lerp(elevatedSurface, other.elevatedSurface, t)!,
      glassSurface: Color.lerp(glassSurface, other.glassSurface, t)!,
      primaryText: Color.lerp(primaryText, other.primaryText, t)!,
      secondaryText: Color.lerp(secondaryText, other.secondaryText, t)!,
      outline: Color.lerp(outline, other.outline, t)!,
      selectedSurface: Color.lerp(selectedSurface, other.selectedSurface, t)!,
      navigationBackground: Color.lerp(
        navigationBackground,
        other.navigationBackground,
        t,
      )!,
      scrim: Color.lerp(scrim, other.scrim, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      error: Color.lerp(error, other.error, t)!,
      infoSurface: Color.lerp(infoSurface, other.infoSurface, t)!,
    );
  }
}

extension TobyThemeContext on BuildContext {
  TobySemanticColors get tobyColors {
    final theme = Theme.of(this);
    return theme.extension<TobySemanticColors>() ??
        (theme.brightness == Brightness.dark
            ? AppTheme._darkSemanticColors
            : AppTheme._lightSemanticColors);
  }
}

abstract final class AppTheme {
  static const _lightSemanticColors = TobySemanticColors(
    pageBackground: Color(0xFFF2F5F9),
    layeredSurface: Color(0xFFFFFFFF),
    elevatedSurface: Color(0xFFEDF3FA),
    glassSurface: Color(0xF2FFFFFF),
    primaryText: Color(0xFF141B27),
    secondaryText: Color(0xFF475569),
    outline: Color(0xFFBBC7D6),
    selectedSurface: Color(0xFFE1EFFD),
    navigationBackground: Color(0xFFFFFFFF),
    scrim: Color(0x99000000),
    success: Color(0xFF14733F),
    warning: Color(0xFF825500),
    error: Color(0xFFB3261E),
    infoSurface: Color(0xFFE6F2FF),
  );

  static const _darkSemanticColors = TobySemanticColors(
    pageBackground: AppColors.background,
    layeredSurface: Color(0xFF121827),
    elevatedSurface: Color(0xFF1B2538),
    glassSurface: Color(0xF2111827),
    primaryText: AppColors.onSurface,
    secondaryText: AppColors.muted,
    outline: AppColors.outline,
    selectedSurface: Color(0xFF162D4A),
    navigationBackground: Color(0xFF111827),
    scrim: Color(0xB3000000),
    success: Color(0xFF74D9A6),
    warning: Color(0xFFFFCC80),
    error: AppColors.error,
    infoSurface: Color(0xFF0D2440),
  );

  static ThemeData get light {
    const colorScheme = ColorScheme.light(
      primary: AppColors.primary,
      onPrimary: AppColors.onPrimary,
      secondary: Color(0xFF007A6B),
      onSecondary: Colors.white,
      error: Color(0xFFB3261E),
      onError: Colors.white,
      surface: Color(0xFFF6F8FC),
      onSurface: Color(0xFF141B27),
      outline: Color(0xFF697586),
    );
    return _build(
      colorScheme: colorScheme,
      scaffoldBackground: const Color(0xFFF2F5F9),
      semanticColors: _lightSemanticColors,
    );
  }

  static ThemeData get dark {
    const colorScheme = ColorScheme.dark(
      primary: AppColors.primary,
      onPrimary: AppColors.onPrimary,
      secondary: AppColors.secondary,
      onSecondary: AppColors.onSecondary,
      error: AppColors.error,
      onError: AppColors.onError,
      surface: AppColors.surface,
      onSurface: AppColors.onSurface,
      outline: AppColors.outline,
    );

    return _build(
      colorScheme: colorScheme,
      scaffoldBackground: AppColors.background,
      semanticColors: _darkSemanticColors,
    );
  }

  static ThemeData _build({
    required ColorScheme colorScheme,
    required Color scaffoldBackground,
    required TobySemanticColors semanticColors,
  }) {
    final baseTheme = ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBackground,
      extensions: [semanticColors],
    );

    return baseTheme.copyWith(
      textTheme: baseTheme.textTheme.apply(
        bodyColor: colorScheme.onSurface,
        displayColor: colorScheme.onSurface,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBackground,
        foregroundColor: colorScheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      dividerTheme: DividerThemeData(
        color: semanticColors.subtleBorder,
        space: 1,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: semanticColors.layeredSurface,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: Colors.black.withValues(alpha: 0.6),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: semanticColors.layeredSurface,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: semanticColors.layeredSurface,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: semanticColors.outline),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: semanticColors.elevatedSurface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: semanticColors.subtleBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: semanticColors.subtleBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colorScheme.primary, width: 2),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colorScheme.onPrimary
              : null,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colorScheme.primary
              : null,
        ),
      ),
      iconTheme: IconThemeData(color: semanticColors.primaryText),
      listTileTheme: ListTileThemeData(
        iconColor: semanticColors.primaryText,
        textColor: semanticColors.primaryText,
        selectedColor: colorScheme.primary,
        selectedTileColor: semanticColors.selectedSurface,
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: semanticColors.navigationBackground,
        selectedItemColor: colorScheme.primary,
        unselectedItemColor: semanticColors.secondaryText,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: semanticColors.navigationBackground,
        surfaceTintColor: Colors.transparent,
        indicatorColor: semanticColors.selectedSurface,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: semanticColors.elevatedSurface,
        contentTextStyle: TextStyle(color: semanticColors.primaryText),
        actionTextColor: colorScheme.primary,
        behavior: SnackBarBehavior.floating,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: semanticColors.layeredSurface,
        surfaceTintColor: Colors.transparent,
        textStyle: TextStyle(color: semanticColors.primaryText),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colorScheme.primary,
        linearTrackColor: semanticColors.outline,
        circularTrackColor: semanticColors.outline,
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: semanticColors.primaryText,
          side: BorderSide(color: semanticColors.outline),
          surfaceTintColor: Colors.transparent,
        ),
      ),
    );
  }
}
