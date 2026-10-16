import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/catalogue/domain/catalogue_models.dart';
import 'package:toby_tv/features/catalogue/presentation/movie_details_screen.dart';
import 'package:toby_tv/features/catalogue/presentation/movie_player_screen.dart';
import 'package:toby_tv/features/playback/domain/playback_session.dart';
import 'package:toby_tv/features/playback/presentation/streaming_player_chrome.dart';
import 'package:toby_tv/features/share_cards/application/movie_share_ports.dart';
import 'package:toby_tv/features/share_cards/application/movie_share_service.dart';
import 'package:toby_tv/features/share_cards/domain/movie_share_card_models.dart';
import 'package:toby_tv/features/share_cards/presentation/movie_share_button.dart';
import 'package:toby_tv/features/share_cards/presentation/movie_share_card.dart';

import '../catalogue/catalogue_test_repository.dart';

const shareTitle = CatalogueTitle(
  id: 'internal-id-must-not-appear',
  kind: CatalogueKind.movie,
  title: 'War Machine',
  slug: 'war-machine',
  synopsis: 'A movie synopsis.',
  releaseYear: 2026,
  maturityRating: 'PG-13',
  runtimeMinutes: 123,
  playbackAvailable: true,
  genres: [CatalogueGenre(name: 'Action', slug: 'action')],
);

const episodeSeries = CatalogueTitle(
  id: 'series-internal-id',
  kind: CatalogueKind.series,
  title: 'The Crown',
  slug: 'the-crown',
  synopsis: 'A royal drama.',
  releaseYear: 2016,
  maturityRating: '16+',
  genres: [CatalogueGenre(name: 'Drama', slug: 'drama')],
);

const shareEpisodeContent = CatalogueEpisode(
  id: 'episode-internal-id',
  seasonNumber: 1,
  episodeNumber: 1,
  title: 'Wolferton Splash',
  synopsis: 'A royal wedding changes everything.',
  runtimeMinutes: 57,
  isAvailable: true,
);

const episodeTarget = EpisodeShareTarget(
  series: episodeSeries,
  episode: shareEpisodeContent,
);

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  test('deep link uses the safe slug contract and rejects unrelated URIs', () {
    final link = TobyMovieDeepLink.forMovie(shareTitle);
    expect(link.toString(), 'tobytv://movie/war-machine');
    expect(TobyMovieDeepLink.movieSlug(link), 'war-machine');
    expect(
      TobyMovieDeepLink.movieSlug(Uri.parse('https://movie/war-machine')),
      isNull,
    );
    expect(
      TobyMovieDeepLink.movieSlug(Uri.parse('tobytv://profile/a')),
      isNull,
    );
  });

  test('outward share text is restrained and contains no dead URI', () {
    final nowWatching = movieShareText(
      shareTitle,
      MovieShareVariant.nowWatching,
    );
    final recommend = movieShareText(shareTitle, MovieShareVariant.recommend);
    expect(nowWatching, "I'm watching War Machine on TOBYTV 🎬");
    expect(recommend, 'You should watch War Machine on TOBYTV.');
    for (final text in [nowWatching, recommend]) {
      expect(text, isNot(contains('tobytv://')));
      expect(text, isNot(contains(shareTitle.id)));
      expect(text, isNot(contains('https://')));
      expect(text, isNot(contains('http://')));
      expect(text.toLowerCase(), isNot(contains('storage')));
      expect(text.toLowerCase(), isNot(contains('firebase')));
      expect(text.toLowerCase(), isNot(contains('progress')));
    }
  });

  test('episode target preserves exact series, season, and episode identity', () {
    final link = TobyEpisodeDeepLink.forEpisode(episodeTarget);
    expect(link.toString(), 'tobytv://episode/the-crown/1/1');
    expect(TobyEpisodeDeepLink.episodeRoute(link), (
      seriesSlug: 'the-crown',
      seasonNumber: 1,
      episodeNumber: 1,
    ));
    expect(
      episodeShareText(episodeTarget),
      'Now watching The Crown — S1 E1: Wolferton Splash on TOBY TV.',
    );
  });

  testWidgets('card renders title, metadata, both variants and fallback', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MovieShareCard(
          title: shareTitle,
          variant: MovieShareVariant.nowWatching,
        ),
      ),
    );
    expect(find.text('War Machine'), findsOneWidget);
    expect(find.text('NOW WATCHING'), findsOneWidget);
    expect(find.text('2026  •  Action'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('share-card-artwork-fallback')),
      findsOneWidget,
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: MovieShareCard(
          title: shareTitle,
          variant: MovieShareVariant.recommend,
        ),
      ),
    );
    expect(find.text('WATCH THIS ON TOBY TV'), findsOneWidget);
  });

  testWidgets('card renders approved artwork when supplied', (tester) async {
    final artwork = MemoryImage(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MovieShareCard(
          title: shareTitle,
          variant: MovieShareVariant.nowWatching,
          artwork: artwork,
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('share-card-artwork')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('share-card-artwork-fallback')),
      findsNothing,
    );
  });

  testWidgets('episode card identifies the exact episode and uses the shared fallback', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MovieShareCard(
          title: episodeSeries,
          variant: MovieShareVariant.nowWatching,
          metadataOverride: 'S1 E1 · Wolferton Splash',
        ),
      ),
    );
    expect(find.text('The Crown'), findsOneWidget);
    expect(find.text('S1 E1 · Wolferton Splash'), findsOneWidget);
    expect(find.byKey(const ValueKey('share-card-artwork-fallback')), findsOneWidget);
  });

  testWidgets('renderer produces a sharp 1080 by 1350 PNG', (tester) async {
    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: OverflowBox(
          minWidth: shareCardLogicalSize.width,
          maxWidth: shareCardLogicalSize.width,
          minHeight: shareCardLogicalSize.height,
          maxHeight: shareCardLogicalSize.height,
          child: RepaintBoundary(
            key: boundaryKey,
            child: const MovieShareCard(
              title: shareTitle,
              variant: MovieShareVariant.recommend,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final boundary =
        boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final renderedImage = await boundary.toImage(
      pixelRatio: shareCardPixelRatio,
    );
    expect(renderedImage.width, shareCardPixelSize.width);
    expect(renderedImage.height, shareCardPixelSize.height);
    renderedImage.dispose();
  });

  testWidgets('service passes PNG and safe text to the native gateway', (
    tester,
  ) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (value) {
            context = value;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    final fileStore = _FakeFileStore();
    final gateway = _FakeShareGateway();
    final service = MovieShareService(
      renderer: _FakeRenderer(),
      fileStore: fileStore,
      gateway: gateway,
    );
    await service.share(context, shareTitle, MovieShareVariant.recommend);
    expect(fileStore.bytes, [1, 2, 3]);
    expect(gateway.path, 'cache/share.png');
    expect(gateway.text, 'You should watch War Machine on TOBYTV.');
    expect(gateway.text, isNot(contains('tobytv://')));
    expect(gateway.text, isNot(contains(shareTitle.id)));
  });

  testWidgets('repeated Share taps deduplicate while preparing', (
    tester,
  ) async {
    final gate = Completer<void>();
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MovieShareButton(
            title: shareTitle,
            variant: MovieShareVariant.recommend,
            shareAction: (_, _, _) {
              calls++;
              return gate.future;
            },
          ),
        ),
      ),
    );
    final button = find.byKey(const ValueKey('movie-share-action'));
    await tester.tap(button);
    await tester.tap(button);
    await tester.pump();
    expect(calls, 1);
    expect(find.byKey(const ValueKey('movie-share-preparing')), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Share'), findsOneWidget);
  });

  testWidgets('episode service sends exact episode text through the native gateway', (
    tester,
  ) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (value) {
            context = value;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    final gateway = _FakeShareGateway();
    final service = EpisodeShareService(
      renderer: _FakeEpisodeRenderer(),
      fileStore: _FakeFileStore(),
      gateway: gateway,
    );
    await service.share(context, episodeTarget);
    expect(gateway.text, 'Now watching The Crown — S1 E1: Wolferton Splash on TOBY TV.');
    expect(gateway.text, isNot(contains(shareEpisodeContent.id)));
    expect(gateway.text, isNot(contains(episodeSeries.id)));
  });

  testWidgets('Movie Details exposes Recommend sharing without a reload', (
    tester,
  ) async {
    var shareCalls = 0;
    final repository = FakeCatalogueRepository(items: const [bigBuckBunny]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [catalogueRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: MovieDetailsScreen(
            slug: bigBuckBunny.slug,
            initialTitle: bigBuckBunny,
            shareAction: (_, title, variant) async {
              shareCalls++;
              expect(title.id, bigBuckBunny.id);
              expect(variant, MovieShareVariant.recommend);
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final share = find.byKey(const ValueKey('movie-share-action'));
    await tester.ensureVisible(share);
    await tester.tap(share);
    await tester.pump();
    expect(shareCalls, 1);
    expect(repository.movieCalls, 1);
  });

  testWidgets('player sharing preserves active playback state and session', (
    tester,
  ) async {
    final driver = _ShareTestPlaybackDriver();
    var sessionCalls = 0;
    var shareCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MoviePlayerScreen(
          title: shareTitle.title,
          titleId: shareTitle.id,
          shareTitle: shareTitle,
          shareAction: (_, _, variant) async {
            shareCalls++;
            expect(variant, MovieShareVariant.nowWatching);
          },
          loadPlaybackSession: () async {
            sessionCalls++;
            return _session();
          },
          driverFactory: (_) => driver,
          systemUiController: const _NoopSystemUi(),
        ),
      ),
    );
    for (var frame = 0; frame < 12; frame++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    final playCalls = driver.playCalls;
    final pauseCalls = driver.pauseCalls;

    final shareButton = tester.widget<IconButton>(
      find.byKey(const ValueKey('movie-share-action')),
    );
    expect(shareButton.onPressed, isNotNull);
    shareButton.onPressed!();
    await tester.pump();
    expect(shareCalls, 1);
    expect(sessionCalls, 1);
    expect(driver.playCalls, playCalls);
    expect(driver.pauseCalls, pauseCalls);
    expect(driver.snapshot.playing, isTrue);
  });
}

class _FakeRenderer implements MovieShareCardRenderer {
  @override
  Future<Uint8List> render(
    BuildContext context,
    CatalogueTitle title,
    MovieShareVariant variant,
  ) async => Uint8List.fromList([1, 2, 3]);
}

class _FakeEpisodeRenderer implements EpisodeShareCardRenderer {
  @override
  Future<Uint8List> renderEpisode(
    BuildContext context,
    EpisodeShareTarget target,
  ) async => Uint8List.fromList([4, 5, 6]);
}

class _FakeFileStore implements ShareCardFileStore {
  List<int>? bytes;

  @override
  Future<String> writeTemporaryPng(Uint8List value) async {
    bytes = value;
    return 'cache/share.png';
  }
}

class _FakeShareGateway implements NativeShareGateway {
  String? path;
  String? text;

  @override
  Future<void> shareImage({required String path, required String text}) async {
    this.path = path;
    this.text = text;
  }
}

class _NoopSystemUi implements PlayerSystemUiController {
  const _NoopSystemUi();

  @override
  Future<void> enterLandscapeImmersive() async {}

  @override
  Future<void> restoreApplicationUi() async {}
}

class _ShareTestPlaybackDriver extends MoviePlaybackDriver {
  var _snapshot = const MoviePlaybackSnapshot(
    initialized: true,
    playing: true,
    position: Duration(seconds: 30),
    duration: Duration(minutes: 2),
  );
  int playCalls = 0;
  int pauseCalls = 0;

  @override
  MoviePlaybackSnapshot get snapshot => _snapshot;

  @override
  Widget buildVideo() => const ColoredBox(color: Colors.black);

  @override
  Future<void> close() async {}

  @override
  Future<void> initialize() async {}

  @override
  Future<void> pause() async {
    pauseCalls++;
    _snapshot = MoviePlaybackSnapshot(
      initialized: true,
      playing: false,
      position: _snapshot.position,
      duration: _snapshot.duration,
    );
  }

  @override
  Future<void> play() async {
    playCalls++;
    _snapshot = MoviePlaybackSnapshot(
      initialized: true,
      playing: true,
      position: _snapshot.position,
      duration: _snapshot.duration,
    );
  }

  @override
  Future<void> seekTo(Duration position) async {}

  @override
  Future<void> setPlaybackSpeed(double speed) async {}
}

PlaybackSession _session() => PlaybackSession(
  playbackUri: Uri.parse('https://stream.mux.com/test.m3u8?token=test'),
  expiresAt: DateTime.now().add(const Duration(hours: 1)),
);
