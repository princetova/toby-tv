import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'local_preferences.dart';

enum VideoQualityPreference { automatic, dataSaver, highest }

enum TextPreference { system, comfortable, large }

enum AppThemePreference { system, light, dark }

class AppSettingsState {
  const AppSettingsState({
    this.autoplay = true,
    this.notifications = true,
    this.videoQuality = VideoQualityPreference.automatic,
    this.textPreference = TextPreference.system,
    this.themePreference = AppThemePreference.system,
  });

  final bool autoplay;
  final bool notifications;
  final VideoQualityPreference videoQuality;
  final TextPreference textPreference;
  final AppThemePreference themePreference;

  AppSettingsState copyWith({
    bool? autoplay,
    bool? notifications,
    VideoQualityPreference? videoQuality,
    TextPreference? textPreference,
    AppThemePreference? themePreference,
  }) => AppSettingsState(
    autoplay: autoplay ?? this.autoplay,
    notifications: notifications ?? this.notifications,
    videoQuality: videoQuality ?? this.videoQuality,
    textPreference: textPreference ?? this.textPreference,
    themePreference: themePreference ?? this.themePreference,
  );
}

final appSettingsProvider =
    AsyncNotifierProvider<AppSettingsController, AppSettingsState>(
      AppSettingsController.new,
    );

class AppSettingsController extends AsyncNotifier<AppSettingsState> {
  static const _autoplayKey = 'settings.autoplay';
  static const _notificationsKey = 'settings.notifications';
  static const _qualityKey = 'settings.videoQuality';
  static const _textKey = 'settings.textPreference';
  static const _themeKey = 'settings.theme';

  LocalPreferenceStore get _store => ref.read(localPreferenceStoreProvider);

  @override
  Future<AppSettingsState> build() async {
    final quality = await _store.getString(_qualityKey);
    final text = await _store.getString(_textKey);
    final theme = await _store.getString(_themeKey);
    return AppSettingsState(
      autoplay: await _store.getBool(_autoplayKey) ?? true,
      notifications: await _store.getBool(_notificationsKey) ?? true,
      videoQuality: VideoQualityPreference.values.firstWhere(
        (value) => value.name == quality,
        orElse: () => VideoQualityPreference.automatic,
      ),
      textPreference: TextPreference.values.firstWhere(
        (value) => value.name == text,
        orElse: () => TextPreference.system,
      ),
      themePreference: AppThemePreference.values.firstWhere(
        (value) => value.name == theme,
        orElse: () => AppThemePreference.system,
      ),
    );
  }

  Future<void> setAutoplay(bool value) async {
    final current = state.value ?? const AppSettingsState();
    state = AsyncData(current.copyWith(autoplay: value));
    await _store.setBool(_autoplayKey, value);
  }

  Future<void> setNotifications(bool value) async {
    final current = state.value ?? const AppSettingsState();
    state = AsyncData(current.copyWith(notifications: value));
    await _store.setBool(_notificationsKey, value);
  }

  Future<void> setVideoQuality(VideoQualityPreference value) async {
    final current = state.value ?? const AppSettingsState();
    state = AsyncData(current.copyWith(videoQuality: value));
    await _store.setString(_qualityKey, value.name);
  }

  Future<void> setTextPreference(TextPreference value) async {
    final current = state.value ?? const AppSettingsState();
    state = AsyncData(current.copyWith(textPreference: value));
    await _store.setString(_textKey, value.name);
  }

  Future<void> setThemePreference(AppThemePreference value) async {
    final current = state.value ?? const AppSettingsState();
    state = AsyncData(current.copyWith(themePreference: value));
    await _store.setString(_themeKey, value.name);
  }
}
