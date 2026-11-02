import 'subtitle_track.dart';

enum PlaybackQuality {
  auto('AUTO', 'Auto'),
  dataSaver('DATA_SAVER', 'Data Saver'),
  p480('480P', '480p'),
  p720('720P', '720p'),
  p1080('1080P', '1080p');

  const PlaybackQuality(this.apiValue, this.label);

  final String apiValue;
  final String label;
}

class PlaybackSession {
  const PlaybackSession({
    required this.playbackUri,
    required this.expiresAt,
    this.mediaAssetId,
    this.subtitleTracks = const [],
  });

  factory PlaybackSession.fromJson(Map<String, dynamic> json) {
    final playbackUri = Uri.tryParse(json['playbackUrl'] as String? ?? '');
    final expiresAt = DateTime.tryParse(json['expiresAt'] as String? ?? '');
    if (playbackUri == null ||
        playbackUri.scheme != 'https' ||
        playbackUri.host != 'stream.mux.com' ||
        playbackUri.queryParameters['token']?.isNotEmpty != true ||
        expiresAt == null) {
      throw const FormatException('Invalid playback session response');
    }
    final mediaAssetId = json['mediaAssetId'] as String?;
    final rawTracks = json['subtitleTracks'];
    final tracks = <PlayerSubtitleTrack>[];
    if (rawTracks is List) {
      for (final value in rawTracks) {
        if (value is Map<String, dynamic>) {
          final track = PlayerSubtitleTrack.tryFromJson(value);
          if (track != null && track.mediaAssetId == mediaAssetId) {
            tracks.add(track);
          }
        }
      }
    }
    return PlaybackSession(
      playbackUri: playbackUri,
      expiresAt: expiresAt,
      mediaAssetId: mediaAssetId?.trim().isEmpty == true ? null : mediaAssetId,
      subtitleTracks: mediaAssetId == null
          ? const []
          : subtitleTracksForMediaAsset(tracks, mediaAssetId),
    );
  }

  final Uri playbackUri;
  final DateTime expiresAt;
  final String? mediaAssetId;
  final List<PlayerSubtitleTrack> subtitleTracks;
}
