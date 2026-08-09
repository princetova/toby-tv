import 'dart:async';

import '../domain/discovery_models.dart';

class PlaybackProgressCoordinator {
  PlaybackProgressCoordinator({
    required this.save,
    this.interval = const Duration(seconds: 15),
  });

  final PlaybackProgressSave save;
  final Duration interval;
  Timer? _timer;
  Duration? _position;
  Duration? _duration;
  Future<void>? _inFlight;
  var _disposed = false;

  void observe(Duration position, Duration duration) {
    if (_disposed || duration <= Duration.zero) return;
    _position = position;
    _duration = duration;
    _timer ??= Timer(interval, () {
      _timer = null;
      unawaited(_flush());
    });
  }

  Future<void> forceSave() {
    _timer?.cancel();
    _timer = null;
    return _flush();
  }

  Future<void> _flush() async {
    if (_disposed || _position == null || _duration == null) return;
    final position = _position!;
    final duration = _duration!;
    _position = null;
    _duration = null;
    try {
      await _inFlight;
      _inFlight = save(position, duration);
      await _inFlight;
    } catch (_) {
      // Playback must remain usable when progress synchronization is offline.
    } finally {
      _inFlight = null;
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
  }
}
