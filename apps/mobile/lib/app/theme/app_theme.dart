import 'package:flutter/material.dart';

import '../../design_system/tokens/app_colors.dart';
import '../../design_system/tokens/app_radius.dart';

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
    final textTheme = _textTheme(baseTheme.textTheme).apply(
      bodyColor: colorScheme.onSurface,
      displayColor: colorScheme.onSurface,
    );

    return baseTheme.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBackground,
        foregroundColor: colorScheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 64,
        titleTextStyle: textTheme.titleLarge,
      ),
      dividerTheme: DividerThemeData(
        color: semanticColors.subtleBorder,
        space: 1,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: semanticColors.layeredSurface,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: Colors.black.withValues(alpha: 0.6),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.large),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: semanticColors.layeredSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.large),
        ),
      ),
      cardTheme: CardThemeData(
        color: semanticColors.layeredSurface,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.medium),
          side: BorderSide(color: semanticColors.outline),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: semanticColors.elevatedSurface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.medium),
          borderSide: BorderSide(color: semanticColors.subtleBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.medium),
          borderSide: BorderSide(color: semanticColors.subtleBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.medium),
          borderSide: BorderSide(color: colorScheme.primary, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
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
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
        titleTextStyle: textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        subtitleTextStyle: textTheme.bodyMedium?.copyWith(
          color: semanticColors.secondaryText,
        ),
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
          minimumSize: const Size(44, 46),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.medium),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(44, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.medium),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(44, 44),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          textStyle: textTheme.labelLarge,
        ),
      ),
      chipTheme: baseTheme.chipTheme.copyWith(
        backgroundColor: semanticColors.layeredSurface,
        selectedColor: semanticColors.selectedSurface,
        side: BorderSide(color: semanticColors.outline),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.medium),
        ),
        labelStyle: textTheme.labelLarge,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      ),
    );
  }

  static TextTheme _textTheme(TextTheme base) => base.copyWith(
    displayLarge: base.displayLarge?.copyWith(
      fontWeight: FontWeight.w800,
      height: 1,
      letterSpacing: -1.2,
    ),
    displayMedium: base.displayMedium?.copyWith(
      fontWeight: FontWeight.w800,
      height: 1.03,
      letterSpacing: -0.9,
    ),
    displaySmall: base.displaySmall?.copyWith(
      fontWeight: FontWeight.w800,
      height: 1.06,
      letterSpacing: -0.7,
    ),
    headlineLarge: base.headlineLarge?.copyWith(
      fontWeight: FontWeight.w800,
      height: 1.08,
      letterSpacing: -0.55,
    ),
    headlineMedium: base.headlineMedium?.copyWith(
      fontWeight: FontWeight.w800,
      height: 1.1,
      letterSpacing: -0.4,
    ),
    headlineSmall: base.headlineSmall?.copyWith(
      fontWeight: FontWeight.w700,
      height: 1.14,
      letterSpacing: -0.25,
    ),
    titleLarge: base.titleLarge?.copyWith(
      fontWeight: FontWeight.w700,
      height: 1.18,
      letterSpacing: -0.2,
    ),
    titleMedium: base.titleMedium?.copyWith(
      fontWeight: FontWeight.w700,
      height: 1.22,
    ),
    titleSmall: base.titleSmall?.copyWith(
      fontWeight: FontWeight.w700,
      height: 1.24,
    ),
    bodyLarge: base.bodyLarge?.copyWith(height: 1.45),
    bodyMedium: base.bodyMedium?.copyWith(height: 1.42),
    bodySmall: base.bodySmall?.copyWith(height: 1.36),
    labelLarge: base.labelLarge?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: 0.1,
    ),
    labelMedium: base.labelMedium?.copyWith(fontWeight: FontWeight.w600),
  );
}
