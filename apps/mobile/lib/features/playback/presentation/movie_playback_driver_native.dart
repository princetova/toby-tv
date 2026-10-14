import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';

import 'movie_playback_driver.dart';

MoviePlaybackDriver createPlatformMoviePlaybackDriver(Uri uri) =>
    _VideoPlayerPlaybackDriver(uri);

class _VideoPlayerPlaybackDriver extends MoviePlaybackDriver {
  _VideoPlayerPlaybackDriver(Uri uri)
    : _controller = VideoPlayerController.networkUrl(
        uri,
        formatHint: VideoFormat.hls,
      ) {
    _controller.addListener(_relayChange);
  }

  final VideoPlayerController _controller;
  var _closed = false;

  @override
  MoviePlaybackSnapshot get snapshot {
    final value = _controller.value;
    return MoviePlaybackSnapshot(
      initialized: value.isInitialized,
      playing: value.isPlaying,
      buffering: value.isBuffering,
      position: value.position,
      duration: value.duration,
      aspectRatio: value.aspectRatio,
      captionText: value.caption.text,
      error: value.hasError ? value.errorDescription : null,
    );
  }

  @override
  Widget buildVideo() => VideoPlayer(_controller);

  @override
  Future<void> initialize() => _controller.initialize();

  @override
  Future<void> play() => _controller.play();

  @override
  Future<void> pause() => _controller.pause();

  @override
  Future<void> seekTo(Duration position) => _controller.seekTo(position);

  @override
  Future<void> setPlaybackSpeed(double speed) =>
      _controller.setPlaybackSpeed(speed);

  void _relayChange() {
    if (!_closed) notifyListeners();
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _controller.removeListener(_relayChange);
    await _controller.dispose();
    super.dispose();
  }
}
