import 'package:flutter/foundation.dart';

import '../../product/application/local_preferences.dart';

enum SubtitleTextColor { white, yellow, cyan, lightGreen }

enum SubtitleTextSize { small, medium, large, extraLarge }

enum SubtitleBackgroundOpacity { none, light, medium, strong, solid }

enum SubtitleShadow { off, light, medium, strong }

class SubtitleStyleState {
  const SubtitleStyleState({
    this.textColor = SubtitleTextColor.white,
    this.textSize = SubtitleTextSize.medium,
    this.backgroundOpacity = SubtitleBackgroundOpacity.strong,
    this.shadow = SubtitleShadow.off,
  });

  static const defaults = SubtitleStyleState();

  final SubtitleTextColor textColor;
  final SubtitleTextSize textSize;
  final SubtitleBackgroundOpacity backgroundOpacity;
  final SubtitleShadow shadow;

  SubtitleStyleState copyWith({
    SubtitleTextColor? textColor,
    SubtitleTextSize? textSize,
    SubtitleBackgroundOpacity? backgroundOpacity,
    SubtitleShadow? shadow,
  }) => SubtitleStyleState(
    textColor: textColor ?? this.textColor,
    textSize: textSize ?? this.textSize,
    backgroundOpacity: backgroundOpacity ?? this.backgroundOpacity,
    shadow: shadow ?? this.shadow,
  );

  @override
  bool operator ==(Object other) =>
      other is SubtitleStyleState &&
      other.textColor == textColor &&
      other.textSize == textSize &&
      other.backgroundOpacity == backgroundOpacity &&
      other.shadow == shadow;

  @override
  int get hashCode =>
      Object.hash(textColor, textSize, backgroundOpacity, shadow);
}

class SubtitleStyleController extends ChangeNotifier {
  SubtitleStyleController(this._store);

  static const _colorKey = 'player.subtitleStyle.color';
  static const _sizeKey = 'player.subtitleStyle.size';
  static const _backgroundKey = 'player.subtitleStyle.backgroundOpacity';
  static const _shadowKey = 'player.subtitleStyle.shadow';

  final LocalPreferenceStore _store;
  SubtitleStyleState _value = SubtitleStyleState.defaults;
  Future<void> _writes = Future<void>.value();
  var _revision = 0;
  var _disposed = false;

  SubtitleStyleState get value => _value;

  Future<void> load() async {
    final revision = _revision;
    try {
      final color = await _store.getString(_colorKey);
      final size = await _store.getString(_sizeKey);
      final background = await _store.getString(_backgroundKey);
      final shadow = await _store.getString(_shadowKey);
      if (_disposed || revision != _revision) return;
      _value = SubtitleStyleState(
        textColor: _readEnum(
          SubtitleTextColor.values,
          color,
          SubtitleStyleState.defaults.textColor,
        ),
        textSize: _readEnum(
          SubtitleTextSize.values,
          size,
          SubtitleStyleState.defaults.textSize,
        ),
        backgroundOpacity: _readEnum(
          SubtitleBackgroundOpacity.values,
          background,
          SubtitleStyleState.defaults.backgroundOpacity,
        ),
        shadow: _readEnum(
          SubtitleShadow.values,
          shadow,
          SubtitleStyleState.defaults.shadow,
        ),
      );
      notifyListeners();
    } on Object {
      // Device preferences are an enhancement; defaults keep playback usable.
    }
  }

  Future<void> setTextColor(SubtitleTextColor value) {
    _setValue(_value.copyWith(textColor: value));
    return _write(_colorKey, value.name);
  }

  Future<void> setTextSize(SubtitleTextSize value) {
    _setValue(_value.copyWith(textSize: value));
    return _write(_sizeKey, value.name);
  }

  Future<void> setBackgroundOpacity(SubtitleBackgroundOpacity value) {
    _setValue(_value.copyWith(backgroundOpacity: value));
    return _write(_backgroundKey, value.name);
  }

  Future<void> setShadow(SubtitleShadow value) {
    _setValue(_value.copyWith(shadow: value));
    return _write(_shadowKey, value.name);
  }

  Future<void> reset() {
    _setValue(SubtitleStyleState.defaults);
    return Future.wait([
      _write(_colorKey, SubtitleStyleState.defaults.textColor.name),
      _write(_sizeKey, SubtitleStyleState.defaults.textSize.name),
      _write(
        _backgroundKey,
        SubtitleStyleState.defaults.backgroundOpacity.name,
      ),
      _write(_shadowKey, SubtitleStyleState.defaults.shadow.name),
    ]);
  }

  void _setValue(SubtitleStyleState next) {
    _revision++;
    if (_value == next) return;
    _value = next;
    notifyListeners();
  }

  Future<void> _write(String key, String value) {
    _writes = _writes
        .then((_) => _store.setString(key, value))
        .onError((_, _) {});
    return _writes;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

T _readEnum<T extends Enum>(List<T> values, String? name, T fallback) {
  for (final value in values) {
    if (value.name == name) return value;
  }
  return fallback;
}
