import 'package:flutter/material.dart';

@immutable
class OfflinePlaybackSnapshot {
  const OfflinePlaybackSnapshot({
    this.initialized = false,
    this.playing = false,
    this.buffering = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.aspectRatio = 16 / 9,
    this.captionText = '',
    this.error,
  });

  final bool initialized;
  final bool playing;
  final bool buffering;
  final Duration position;
  final Duration duration;
  final double aspectRatio;
  final String captionText;
  final String? error;
}

abstract class OfflinePlaybackDriver extends ChangeNotifier {
  OfflinePlaybackSnapshot get snapshot;
  Widget buildVideo();
  Future<void> initialize();
  Future<void> play();
  Future<void> pause();
  Future<void> seekTo(Duration position);
  Future<void> setPlaybackSpeed(double speed);
  Future<void> close();
}

typedef OfflinePlaybackDriverFactory =
    OfflinePlaybackDriver Function(String localPath);
