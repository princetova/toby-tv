import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/playback/domain/subtitle_track.dart';
import 'package:toby_tv/features/playback/presentation/browser_subtitle_track_matching.dart';

void main() {
  const english = PlayerSubtitleTrack(
    id: 'caption-en',
    mediaAssetId: 'asset-1',
    language: SubtitleLanguage.english,
    label: 'English',
  );

  test('maps the English caption language code to the browser text track', () {
    expect(
      browserSubtitleTrackIndex(
        tracks: const [
          BrowserSubtitleTrack(language: 'fr', label: 'French'),
          BrowserSubtitleTrack(language: 'en', label: 'English'),
        ],
        selected: english,
      ),
      1,
    );
  });

  test(
    'uses the label only to resolve otherwise identical language tracks',
    () {
      expect(
        browserSubtitleTrackIndex(
          tracks: const [
            BrowserSubtitleTrack(language: 'en-US', label: 'English (US)'),
            BrowserSubtitleTrack(language: 'en-GB', label: 'English'),
          ],
          selected: english,
        ),
        1,
      );
    },
  );

  test('does not select a browser track for a different caption language', () {
    expect(
      browserSubtitleTrackIndex(
        tracks: const [BrowserSubtitleTrack(language: 'fr', label: 'French')],
        selected: english,
      ),
      -1,
    );
  });
}
