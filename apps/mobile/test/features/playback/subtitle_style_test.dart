import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/playback/application/subtitle_style_controller.dart';
import 'package:toby_tv/features/playback/presentation/streaming_player_chrome.dart';
import 'package:toby_tv/features/product/application/local_preferences.dart';

void main() {
  test('core subtitle language registry uses stable canonical codes', () {
    expect(SubtitleLanguage.values.map((language) => language.code).toList(), [
      'en',
      'fr',
      'es',
      'pt',
      'ar',
      'de',
    ]);
    for (final language in SubtitleLanguage.values) {
      expect(SubtitleLanguage.fromCode(language.code), language);
      expect(SubtitleLanguage.fromCode(language.code.toUpperCase()), language);
    }
    expect(SubtitleLanguage.fromCode('it'), isNull);
    expect(SubtitleLanguage.fromCode(''), isNull);
  });

  test('tracks are isolated and deduplicated by media asset and language', () {
    final tracks = [
      _track('movie-en', 'movie-a', SubtitleLanguage.english),
      _track('movie-fr', 'movie-a', SubtitleLanguage.french),
      _track('movie-en-duplicate', 'movie-a', SubtitleLanguage.english),
      _track('episode-ar', 'episode-a1', SubtitleLanguage.arabic),
      _track('episode-es', 'episode-a2', SubtitleLanguage.spanish),
    ];

    expect(
      subtitleTracksForMediaAsset(tracks, 'movie-a').map((track) => track.id),
      ['movie-en', 'movie-fr'],
    );
    expect(
      subtitleTracksForMediaAsset(
        tracks,
        'episode-a1',
      ).map((track) => track.language),
      [SubtitleLanguage.arabic],
    );
    expect(
      subtitleTracksForMediaAsset(
        tracks,
        'episode-a2',
      ).map((track) => track.language),
      [SubtitleLanguage.spanish],
    );
    expect(subtitleTracksForMediaAsset(tracks, 'movie-b'), isEmpty);
  });

  test('subtitle style persists and reset writes every default', () async {
    final store = _MemoryPreferences();
    final first = SubtitleStyleController(store);
    addTearDown(first.dispose);

    await first.setTextColor(SubtitleTextColor.cyan);
    await first.setTextSize(SubtitleTextSize.extraLarge);
    await first.setBackgroundOpacity(SubtitleBackgroundOpacity.light);
    await first.setShadow(SubtitleShadow.medium);

    final restored = SubtitleStyleController(store);
    addTearDown(restored.dispose);
    await restored.load();
    expect(
      restored.value,
      const SubtitleStyleState(
        textColor: SubtitleTextColor.cyan,
        textSize: SubtitleTextSize.extraLarge,
        backgroundOpacity: SubtitleBackgroundOpacity.light,
        shadow: SubtitleShadow.medium,
      ),
    );

    await restored.reset();
    final afterReset = SubtitleStyleController(store);
    addTearDown(afterReset.dispose);
    await afterReset.load();
    expect(afterReset.value, SubtitleStyleState.defaults);
  });

  testWidgets(
    'player preview and active caption update without replacing video',
    (tester) async {
      final store = _MemoryPreferences();
      final videoKey = GlobalKey();
      await tester.pumpWidget(_player(store, videoKey));
      await tester.pump();

      final originalVideo = tester.widget(find.byKey(videoKey));
      expect(find.text('A visible caption'), findsOneWidget);

      tester
          .widget<IconButton>(
            find.byKey(const ValueKey('subtitle-test-settings')),
          )
          .onPressed!();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('subtitle-test-subtitle-style')),
        180,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(
        find.byKey(const ValueKey('subtitle-test-subtitle-style')),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('This is how your subtitles will look.'),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('subtitle-test-subtitle-color-yellow')),
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('subtitle-test-subtitle-size-extraLarge')),
        160,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(
        find.byKey(const ValueKey('subtitle-test-subtitle-size-extraLarge')),
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('subtitle-test-subtitle-background-light')),
        160,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(
        find.byKey(const ValueKey('subtitle-test-subtitle-background-light')),
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('subtitle-test-subtitle-shadow-strong')),
        160,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('subtitle-test-subtitle-shadow-strong')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('subtitle-test-subtitle-shadow-strong')),
      );
      await tester.pump();

      final preview = tester.widget<SubtitleCaption>(
        find.byKey(const ValueKey('subtitle-test-subtitle-style-preview')),
      );
      expect(preview.style.textColor, SubtitleTextColor.yellow);
      expect(preview.style.textSize, SubtitleTextSize.extraLarge);
      expect(preview.style.backgroundOpacity, SubtitleBackgroundOpacity.light);
      expect(preview.style.shadow, SubtitleShadow.strong);

      Navigator.of(
        tester.element(
          find.byKey(const ValueKey('subtitle-test-subtitle-shadow-strong')),
        ),
      ).pop();
      await tester.pumpAndSettle();
      final caption = tester.widget<SubtitleCaption>(
        find.byKey(const ValueKey('subtitle-test-subtitle-caption')),
      );
      expect(caption.style, preview.style);
      expect(tester.widget(find.byKey(videoKey)), same(originalVideo));
    },
  );

  testWidgets('persisted style survives player recreation', (tester) async {
    final store = _MemoryPreferences({
      'player.subtitleStyle.color': SubtitleTextColor.lightGreen.name,
      'player.subtitleStyle.size': SubtitleTextSize.large.name,
      'player.subtitleStyle.backgroundOpacity':
          SubtitleBackgroundOpacity.solid.name,
      'player.subtitleStyle.shadow': SubtitleShadow.light.name,
    });

    await tester.pumpWidget(_player(store, GlobalKey()));
    await tester.pump();
    await tester.pump();

    final caption = tester.widget<SubtitleCaption>(
      find.byKey(const ValueKey('subtitle-test-subtitle-caption')),
    );
    expect(
      caption.style,
      const SubtitleStyleState(
        textColor: SubtitleTextColor.lightGreen,
        textSize: SubtitleTextSize.large,
        backgroundOpacity: SubtitleBackgroundOpacity.solid,
        shadow: SubtitleShadow.light,
      ),
    );
  });

  testWidgets('large captions remain bounded in portrait and landscape', (
    tester,
  ) async {
    Future<void> pumpAt(Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        _player(
          _MemoryPreferences({
            'player.subtitleStyle.size': SubtitleTextSize.extraLarge.name,
          }),
          GlobalKey(),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      final rect = tester.getRect(
        find.byKey(const ValueKey('subtitle-test-subtitle-caption')),
      );
      expect(rect.width, greaterThan(0));
      expect(rect.height, greaterThan(0));
    }

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpAt(const Size(360, 720));
    await pumpAt(const Size(720, 360));
  });

  testWidgets(
    'available tracks, Off, RTL and styling survive language switching',
    (tester) async {
      final store = _MemoryPreferences({
        'player.subtitleStyle.color': SubtitleTextColor.yellow.name,
        'player.subtitleStyle.shadow': SubtitleShadow.medium.name,
      });
      await tester.pumpWidget(_LanguagePlayer(store: store));
      await tester.pump();

      tester
          .widget<IconButton>(
            find.byKey(const ValueKey('language-test-captions')),
          )
          .onPressed!();
      await tester.pumpAndSettle();
      expect(find.text('Off'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('Arabic'), findsOneWidget);
      expect(find.text('French'), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey('language-test-captions-ar-track')),
      );
      await tester.pumpAndSettle();
      final arabicCaption = tester.widget<SubtitleCaption>(
        find.byKey(const ValueKey('language-test-subtitle-caption')),
      );
      expect(arabicCaption.textDirection, TextDirection.rtl);
      expect(arabicCaption.style.textColor, SubtitleTextColor.yellow);
      expect(arabicCaption.style.shadow, SubtitleShadow.medium);

      tester
          .widget<IconButton>(
            find.byKey(const ValueKey('language-test-captions')),
          )
          .onPressed!();
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('language-test-captions-off')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('language-test-subtitle-caption')),
        findsNothing,
      );
    },
  );
}

PlayerSubtitleTrack _track(
  String id,
  String mediaAssetId,
  SubtitleLanguage language,
) => PlayerSubtitleTrack(
  id: id,
  mediaAssetId: mediaAssetId,
  language: language,
  label: language.label,
);

class _LanguagePlayer extends StatefulWidget {
  const _LanguagePlayer({required this.store});

  final LocalPreferenceStore store;

  @override
  State<_LanguagePlayer> createState() => _LanguagePlayerState();
}

class _LanguagePlayerState extends State<_LanguagePlayer> {
  String? selectedId = 'en-track';

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: AppTheme.dark,
    home: Scaffold(
      body: StreamingPlayerChrome(
        keyPrefix: 'language-test',
        title: 'Language Test',
        video: const ColoredBox(color: Colors.black),
        initialized: true,
        playing: false,
        buffering: false,
        starting: false,
        position: const Duration(seconds: 10),
        duration: const Duration(minutes: 2),
        aspectRatio: 16 / 9,
        mediaAssetId: 'movie-a',
        captionText: 'مرحبا بكم في توبي تي في',
        playbackSpeed: 1,
        onBack: () {},
        onPlayPause: () {},
        onSeek: (_) {},
        onPlaybackSpeedChanged: (_) {},
        subtitleTracks: [
          _track('en-track', 'movie-a', SubtitleLanguage.english),
          _track('ar-track', 'movie-a', SubtitleLanguage.arabic),
          _track('fr-track', 'movie-b', SubtitleLanguage.french),
        ],
        selectedSubtitleId: selectedId,
        onSubtitleSelected: (id) => setState(() => selectedId = id),
        subtitleStyleStore: widget.store,
      ),
    ),
  );
}

Widget _player(LocalPreferenceStore store, Key videoKey) => MaterialApp(
  theme: AppTheme.dark,
  home: Scaffold(
    body: StreamingPlayerChrome(
      keyPrefix: 'subtitle-test',
      title: 'Subtitle Test',
      video: ColoredBox(key: videoKey, color: Colors.black),
      initialized: true,
      playing: false,
      buffering: false,
      starting: false,
      position: const Duration(seconds: 10),
      duration: const Duration(minutes: 2),
      aspectRatio: 16 / 9,
      mediaAssetId: 'subtitle-test-asset',
      captionText: 'A visible caption',
      playbackSpeed: 1,
      onBack: () {},
      onPlayPause: () {},
      onSeek: (_) {},
      onPlaybackSpeedChanged: (_) {},
      subtitleTracks: const [
        PlayerSubtitleTrack(
          id: 'en-track',
          mediaAssetId: 'subtitle-test-asset',
          language: SubtitleLanguage.english,
          label: 'English',
        ),
      ],
      selectedSubtitleId: 'en-track',
      onSubtitleSelected: (_) {},
      subtitleStyleStore: store,
    ),
  ),
);

class _MemoryPreferences implements LocalPreferenceStore {
  _MemoryPreferences([Map<String, Object>? initial]) {
    if (initial != null) values.addAll(initial);
  }

  final values = <String, Object>{};

  @override
  Future<bool?> getBool(String key) async => values[key] as bool?;

  @override
  Future<String?> getString(String key) async => values[key] as String?;

  @override
  Future<Set<String>> getStringSet(String key) async => <String>{};

  @override
  Future<void> setBool(String key, bool value) async => values[key] = value;

  @override
  Future<void> setString(String key, String value) async => values[key] = value;

  @override
  Future<void> setStringSet(String key, Set<String> value) async {}
}
