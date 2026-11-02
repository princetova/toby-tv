import 'dart:async';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:video_player_web_hls/hls.dart' as hls;
import 'package:web/web.dart' as web;

import '../domain/subtitle_track.dart';
import 'browser_subtitle_track_matching.dart';
import 'movie_playback_driver.dart';

MoviePlaybackDriver createPlatformMoviePlaybackDriver(Uri uri) =>
    _WebHlsMoviePlaybackDriver(uri);

/// hls.js exposes the selected subtitle rendition separately from the browser's
/// text-track list. Both are set below: hls.js fetches the chosen rendition and
/// the browser draws its cues.
extension _HlsSubtitleSelection on hls.Hls {
  external set subtitleTrack(int value);
  external void destroy();
}

class _WebHlsMoviePlaybackDriver extends MoviePlaybackDriver {
  _WebHlsMoviePlaybackDriver(this._uri)
    : _viewType = 'toby-tv-hls-video-${_nextViewType++}' {
    _video = web.HTMLVideoElement()
      ..autoplay = false
      ..controls = false
      ..playsInline = true
      ..preload = 'auto'
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.objectFit = 'contain';

    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int _) => _video,
    );

    _subscriptions.addAll([
      _video.onCanPlay.listen((_) => _update(initialized: true)),
      _video.onLoadedMetadata.listen((_) => _update(initialized: true)),
      _video.onTimeUpdate.listen((_) => _update()),
      _video.onPlay.listen((_) => _update()),
      _video.onPause.listen((_) => _update()),
      _video.onWaiting.listen((_) => _update(buffering: true)),
      _video.onPlaying.listen((_) => _update(buffering: false)),
      _video.onEnded.listen((_) => _update()),
      _video.onError.listen((_) {
        final error = _video.error;
        _update(error: error?.message ?? 'The video stream could not start.');
      }),
    ]);
    _video.textTracks.onaddtrack = ((web.Event _) {
      _applySubtitleSelection();
    }).toJS;
  }

  static var _nextViewType = 0;

  final Uri _uri;
  final String _viewType;
  final List<StreamSubscription<web.Event>> _subscriptions = [];

  late final web.HTMLVideoElement _video;
  hls.Hls? _hls;
  PlayerSubtitleTrack? _selectedSubtitleTrack;
  var _closed = false;
  var _initialized = false;
  var _buffering = false;
  String? _error;

  @override
  bool get supportsInPlaceSubtitleSelection => true;

  @override
  MoviePlaybackSnapshot get snapshot {
    final width = _video.videoWidth;
    final height = _video.videoHeight;
    final duration = _video.duration;
    return MoviePlaybackSnapshot(
      initialized: _initialized,
      playing: !_video.paused,
      buffering: _buffering,
      position: Duration(milliseconds: (_video.currentTime * 1000).round()),
      duration: Duration(
        milliseconds: duration.isFinite && duration >= 0
            ? (duration * 1000).round()
            : 0,
      ),
      aspectRatio: width > 0 && height > 0 ? width / height : 16 / 9,
      error: _error,
    );
  }

  @override
  Widget buildVideo() => HtmlElementView(viewType: _viewType);

  @override
  Future<void> initialize() async {
    if (hls.isSupported()) {
      final player = hls.Hls(
        hls.HlsConfig(xhrSetup: ((web.XMLHttpRequest _, String _) {}).toJS),
      );
      _hls = player;
      player
        ..attachMedia(_video)
        ..on(
          'hlsMediaAttached',
          ((String _, JSObject _) => player.loadSource(_uri.toString())).toJS,
        )
        ..on(
          'hlsSubtitleTracksUpdated',
          ((String _, JSObject _) => _applySubtitleSelection()).toJS,
        )
        ..on(
          'hlsError',
          ((String _, JSObject _) {
            if (!_initialized) {
              _update(error: 'The video stream could not start.');
            }
          }).toJS,
        );
      return;
    }

    _video
      ..src = _uri.toString()
      ..load();
  }

  @override
  Future<void> play() => _video.play().toDart;

  @override
  Future<void> pause() async => _video.pause();

  @override
  Future<void> seekTo(Duration position) async {
    _video.currentTime = position.inMilliseconds / 1000;
  }

  @override
  Future<void> setPlaybackSpeed(double speed) async {
    _video.playbackRate = speed;
  }

  @override
  Future<void> setSubtitleTrack(PlayerSubtitleTrack? track) async {
    _selectedSubtitleTrack = track;
    _applySubtitleSelection();
  }

  void _applySubtitleSelection() {
    if (_closed) return;

    final textTracks = <web.TextTrack>[];
    final allTracks = _video.textTracks;
    for (var index = 0; index < allTracks.length; index++) {
      final track = allTracks[index];
      if (track.kind == 'subtitles' || track.kind == 'captions') {
        textTracks.add(track);
      }
    }

    final selected = _selectedSubtitleTrack;
    final selectedIndex = selected == null
        ? -1
        : browserSubtitleTrackIndex(
            tracks: textTracks
                .map(
                  (track) => BrowserSubtitleTrack(
                    language: track.language,
                    label: track.label,
                  ),
                )
                .toList(growable: false),
            selected: selected,
          );

    // `subtitleTrack` uses the subtitle-only index, matching [textTracks]
    // after non-caption tracks have been removed above.
    _hls?.subtitleTrack = selectedIndex;
    for (var index = 0; index < textTracks.length; index++) {
      textTracks[index].mode = index == selectedIndex ? 'showing' : 'disabled';
    }
  }

  void _update({bool? initialized, bool? buffering, String? error}) {
    if (_closed) return;
    if (initialized != null) _initialized = initialized;
    if (buffering != null) _buffering = buffering;
    if (error != null) _error = error;
    notifyListeners();
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _video.pause();
    _video.src = '';
    _video.load();
    _hls?.destroy();
    super.dispose();
  }
}
