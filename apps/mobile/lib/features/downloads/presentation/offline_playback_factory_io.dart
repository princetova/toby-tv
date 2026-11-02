import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';

import 'offline_playback_driver.dart';

OfflinePlaybackDriver createOfflinePlaybackDriver(String localPath) =>
    _FilePlaybackDriver(localPath);

class _FilePlaybackDriver extends OfflinePlaybackDriver {
  _FilePlaybackDriver(String localPath)
    : _controller = VideoPlayerController.file(File(localPath)) {
    _controller.addListener(_relay);
  }

  final VideoPlayerController _controller;
  var _closed = false;

  @override
  OfflinePlaybackSnapshot get snapshot {
    final value = _controller.value;
    return OfflinePlaybackSnapshot(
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
  Future<void> pause() => _controller.pause();

  @override
  Future<void> play() => _controller.play();

  @override
  Future<void> seekTo(Duration position) => _controller.seekTo(position);

  @override
  Future<void> setPlaybackSpeed(double speed) =>
      _controller.setPlaybackSpeed(speed);

  void _relay() {
    if (!_closed) notifyListeners();
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _controller.removeListener(_relay);
    await _controller.dispose();
    super.dispose();
  }
}
