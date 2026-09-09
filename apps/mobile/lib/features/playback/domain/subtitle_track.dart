class PlayerSubtitleTrack {
  const PlayerSubtitleTrack({
    required this.id,
    required this.mediaAssetId,
    required this.language,
    required this.label,
  });

  static PlayerSubtitleTrack? tryFromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final mediaAssetId = json['mediaAssetId'];
    final label = json['displayLabel'];
    final language = SubtitleLanguage.fromCode(
      json['languageCode'] as String? ?? '',
    );
    if (id is! String ||
        id.trim().isEmpty ||
        mediaAssetId is! String ||
        mediaAssetId.trim().isEmpty ||
        label is! String ||
        label.trim().isEmpty ||
        language == null) {
      return null;
    }
    return PlayerSubtitleTrack(
      id: id,
      mediaAssetId: mediaAssetId,
      language: language,
      label: label,
    );
  }

  final String id;
  final String mediaAssetId;
  final SubtitleLanguage language;
  final String label;

  String get languageCode => language.code;
}

enum SubtitleLanguage {
  english('en', 'English'),
  french('fr', 'French'),
  spanish('es', 'Spanish'),
  portuguese('pt', 'Portuguese'),
  arabic('ar', 'Arabic'),
  german('de', 'German');

  const SubtitleLanguage(this.code, this.label);

  final String code;
  final String label;

  static SubtitleLanguage? fromCode(String code) {
    final normalized = code.trim().toLowerCase();
    for (final language in values) {
      if (language.code == normalized) return language;
    }
    return null;
  }
}

List<PlayerSubtitleTrack> subtitleTracksForMediaAsset(
  Iterable<PlayerSubtitleTrack> tracks,
  String mediaAssetId,
) {
  final trackIds = <String>{};
  final languages = <SubtitleLanguage>{};
  final result = <PlayerSubtitleTrack>[];
  for (final track in tracks) {
    if (track.mediaAssetId != mediaAssetId ||
        track.id.trim().isEmpty ||
        track.label.trim().isEmpty ||
        trackIds.contains(track.id) ||
        languages.contains(track.language)) {
      continue;
    }
    trackIds.add(track.id);
    languages.add(track.language);
    result.add(track);
  }
  return result;
}
