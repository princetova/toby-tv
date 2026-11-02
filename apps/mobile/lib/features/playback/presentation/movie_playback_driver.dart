import 'package:flutter/material.dart';

import '../domain/subtitle_track.dart';

@immutable
class MoviePlaybackSnapshot {
  const MoviePlaybackSnapshot({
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

abstract class MoviePlaybackDriver extends ChangeNotifier {
  MoviePlaybackSnapshot get snapshot;

  /// Web HLS exposes its actual text tracks to the browser. Drivers which can
  /// control those tracks directly opt in so the player need not reload a
  /// signed stream just to turn captions on or off.
  bool get supportsInPlaceSubtitleSelection => false;

  Widget buildVideo();

  Future<void> initialize();

  Future<void> play();

  Future<void> pause();

  Future<void> seekTo(Duration position);

  Future<void> setPlaybackSpeed(double speed);

  Future<void> setSubtitleTrack(PlayerSubtitleTrack? track) async {}

  Future<void> close();
}

typedef MoviePlaybackDriverFactory = MoviePlaybackDriver Function(Uri uri);
