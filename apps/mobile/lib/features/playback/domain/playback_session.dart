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
  const PlaybackSession({required this.playbackUri, required this.expiresAt});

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
    return PlaybackSession(playbackUri: playbackUri, expiresAt: expiresAt);
  }

  final Uri playbackUri;
  final DateTime expiresAt;
}
