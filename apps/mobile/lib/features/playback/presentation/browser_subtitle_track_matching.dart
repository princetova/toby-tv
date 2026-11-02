import '../domain/subtitle_track.dart';

/// The browser does not receive TOBY TV's database caption ID in the HLS text
/// track. Mux does expose the language and label, and the catalogue permits one
/// READY caption per language for a media asset. Prefer the machine-readable
/// language match, then use the label only to break a tie.
int browserSubtitleTrackIndex({
  required List<BrowserSubtitleTrack> tracks,
  required PlayerSubtitleTrack selected,
}) {
  final language = _normaliseLanguage(selected.languageCode);
  final candidates = <int>[];

  for (var index = 0; index < tracks.length; index++) {
    if (_normaliseLanguage(tracks[index].language) == language) {
      candidates.add(index);
    }
  }

  if (candidates.length == 1) return candidates.single;

  final selectedLabel = selected.label.trim().toLowerCase();
  for (final index in candidates) {
    if (tracks[index].label.trim().toLowerCase() == selectedLabel) {
      return index;
    }
  }

  return candidates.isEmpty ? -1 : candidates.first;
}

class BrowserSubtitleTrack {
  const BrowserSubtitleTrack({required this.language, required this.label});

  final String language;
  final String label;
}

String _normaliseLanguage(String value) {
  final normalised = value.trim().toLowerCase().replaceAll('_', '-');
  return normalised.split('-').first;
}
