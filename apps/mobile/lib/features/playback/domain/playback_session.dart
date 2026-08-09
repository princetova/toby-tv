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
