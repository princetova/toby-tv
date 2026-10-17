import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/catalogue/domain/catalogue_models.dart';
import 'package:toby_tv/features/catalogue/presentation/movie_details_screen.dart';
import 'package:toby_tv/features/downloads/data/download_session_repository.dart';
import 'package:toby_tv/features/downloads/application/download_session_controller.dart';
import 'package:toby_tv/features/downloads/application/local_download_manager.dart';
import 'package:toby_tv/features/downloads/data/download_transport.dart';
import 'package:toby_tv/features/downloads/data/local_download_store.dart';
import 'package:toby_tv/features/downloads/data/local_download_store_stub.dart';
import 'package:toby_tv/features/downloads/domain/download_session.dart';
import 'package:toby_tv/features/downloads/domain/local_download.dart';
import 'package:toby_tv/features/profile/presentation/downloads_screen.dart';

import '../catalogue/catalogue_test_repository.dart';

const movie = CatalogueTitle(
  id: '10000000-0000-4000-8000-000000000001',
  kind: CatalogueKind.movie,
  title: 'Download Test Movie',
  slug: 'download-test-movie',
  synopsis: 'A fictional movie used only for widget testing.',
  releaseYear: 2026,
  maturityRating: 'PG',
  runtimeMinutes: 90,
  playbackAvailable: true,
  genres: [],
);
const downloadOwner = LocalDownloadOwnerScope(accountId: 'account-a');

void main() {
  testWidgets('Movie details offers exactly three download qualities', (
    tester,
  ) async {
    final downloads = _DownloadRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localDownloadOwnerScopeProvider.overrideWithValue(downloadOwner),
          catalogueRepositoryProvider.overrideWithValue(
            FakeCatalogueRepository(items: const [movie]),
          ),
          localDownloadStoreProvider.overrideWithValue(
            const UnsupportedLocalDownloadStore(),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: MovieDetailsScreen(
            slug: movie.slug,
            downloadRepository: downloads,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final downloadAction = find.byKey(const ValueKey('movie-download-action'));
    expect(downloadAction, findsOneWidget);
    await tester.ensureVisible(downloadAction);
    await tester.tap(downloadAction);
    await tester.pumpAndSettle();

    final sheet = find.byKey(const ValueKey('download-quality-sheet'));
    expect(sheet, findsOneWidget);
    for (final label in ['Data Saver', '480p', '720p']) {
      expect(
        find.descendant(of: sheet, matching: find.text(label)),
        findsOneWidget,
      );
    }
    expect(find.text('1080p'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('download-quality-p720')));
    await tester.pumpAndSettle();

    expect(downloads.lastTitleId, movie.id);
    expect(downloads.lastQuality, DownloadQuality.p720);
    expect(
      find.text(
        'Offline saving is available in the Android and iOS mobile apps.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('stream.mux.com'), findsNothing);
  });

  testWidgets('leaving Movie details does not cancel manager-owned transfer', (
    tester,
  ) async {
    final downloads = _ControlledDownloadRepository();
    final store = _MemoryStore();
    final transport = _ControlledTransport();
    final hostKey = GlobalKey<_DetailsHostState>();
    final container = ProviderContainer(
      overrides: [
        localDownloadOwnerScopeProvider.overrideWithValue(downloadOwner),
        catalogueRepositoryProvider.overrideWithValue(
          FakeCatalogueRepository(items: const [movie]),
        ),
        catalogueDetailRetentionDurationProvider.overrideWithValue(
          Duration.zero,
        ),
        localDownloadStoreProvider.overrideWithValue(store),
        downloadTransportProvider.overrideWithValue(transport),
        downloadSessionRepositoryProvider.overrideWithValue(downloads),
        downloadProgressThrottleProvider.overrideWithValue(Duration.zero),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.dark,
          home: _DetailsHost(
            key: hostKey,
            child: MovieDetailsScreen(
              slug: movie.slug,
              downloadRepository: downloads,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final action = find.byKey(const ValueKey('movie-download-action'));
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('download-quality-p720')));
    await tester.pump();

    expect(
      container.read(localDownloadManagerProvider).records.single.status,
      LocalDownloadStatus.queued,
    );

    hostKey.currentState!.hideDetails();
    await tester.pump();
    expect(find.byType(MovieDetailsScreen), findsNothing);
    expect(find.byType(DownloadsScreen), findsOneWidget);
    expect(find.text(movie.title), findsOneWidget);
    expect(find.text('Preparing download…'), findsOneWidget);

    await downloads.requested.future;
    downloads.complete(readySession());
    await transport.started.future;
    await tester.pump();
    expect(find.textContaining('Downloading'), findsOneWidget);

    transport.release.complete();
    await transport.finished.future;
    await tester.pump();

    expect(
      container.read(localDownloadManagerProvider).records.single.status,
      LocalDownloadStatus.complete,
    );
  });

  testWidgets('PREPARING exposes safe debug quality and poll count', (
    tester,
  ) async {
    final downloads = _PreparingDownloadRepository();
    final store = _MemoryStore();
    final pollDelay = Completer<void>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localDownloadOwnerScopeProvider.overrideWithValue(downloadOwner),
          catalogueRepositoryProvider.overrideWithValue(
            FakeCatalogueRepository(items: const [movie]),
          ),
          localDownloadStoreProvider.overrideWithValue(store),
          localDownloadPollDelayProvider.overrideWithValue(
            (_) => pollDelay.future,
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: MovieDetailsScreen(
            slug: movie.slug,
            downloadRepository: downloads,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final action = find.byKey(const ValueKey('movie-download-action'));
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('download-quality-p480')));
    await tester.pump();
    await tester.pump();

    expect(find.text('Preparing download…'), findsOneWidget);
    expect(find.text('Debug: RENDITION_PREPARING'), findsOneWidget);
    expect(find.text('Requested: 480p · Poll attempts: 1'), findsOneWidget);
    expect(find.textContaining('token='), findsNothing);

    await tester.tap(find.byKey(const ValueKey('movie-download-cancel')));
    await tester.pumpAndSettle();
  });
}

class _DownloadRepository implements DownloadSessionRepository {
  String? lastTitleId;
  DownloadQuality? lastQuality;

  @override
  Future<DownloadSession> create({
    String? titleId,
    String? episodeId,
    required DownloadQuality quality,
  }) async {
    lastTitleId = titleId;
    lastQuality = quality;
    return DownloadSession(
      status: DownloadSessionStatus.ready,
      quality: quality,
      message: 'Ready',
      downloadUri: Uri.parse(
        'https://stream.mux.com/protected/720p.mp4?token=temporary',
      ),
      expiresAt: DateTime.utc(2099),
    );
  }
}

class _DetailsHost extends StatefulWidget {
  const _DetailsHost({required this.child, super.key});
  final Widget child;

  @override
  State<_DetailsHost> createState() => _DetailsHostState();
}

class _DetailsHostState extends State<_DetailsHost> {
  var visible = true;

  void hideDetails() => setState(() => visible = false);

  @override
  Widget build(BuildContext context) =>
      visible ? widget.child : const Scaffold(body: DownloadsScreen());
}

class _ControlledDownloadRepository implements DownloadSessionRepository {
  final requested = Completer<void>();
  final _response = Completer<DownloadSession>();

  void complete(DownloadSession session) => _response.complete(session);

  @override
  Future<DownloadSession> create({
    String? titleId,
    String? episodeId,
    required DownloadQuality quality,
  }) {
    if (!requested.isCompleted) requested.complete();
    return _response.future;
  }
}

class _PreparingDownloadRepository implements DownloadSessionRepository {
  @override
  Future<DownloadSession> create({
    String? titleId,
    String? episodeId,
    required DownloadQuality quality,
  }) async => DownloadSession(
    status: DownloadSessionStatus.preparing,
    quality: quality,
    message: 'Preparing',
    retryAfterSeconds: 5,
  );
}

DownloadSession readySession() => DownloadSession(
  status: DownloadSessionStatus.ready,
  quality: DownloadQuality.p720,
  message: 'Ready',
  downloadUri: Uri.parse(
    'https://stream.mux.com/protected/720p.mp4?token=temporary',
  ),
  expiresAt: DateTime.utc(2099),
);

class _MemoryStore implements LocalDownloadStore {
  List<LocalDownloadRecord> records = [];
  final Set<String> files = {};
  final Map<String, List<int>> parts = {};

  @override
  bool get supported => true;

  @override
  Future<bool> fileExists(String path) async => files.contains(path);

  @override
  Future<int?> fileLength(String path) async => files.contains(path) ? 2 : null;

  @override
  Future<List<LocalDownloadRecord>> load() async => [...records];

  @override
  Future<int> partLength(String recordId) async => parts[recordId]?.length ?? 0;

  @override
  Future<LocalDownloadByteSink> openPart(
    String recordId, {
    bool append = false,
  }) async {
    if (!append) parts[recordId] = [];
    parts.putIfAbsent(recordId, () => []);
    return _Sink(parts[recordId]!);
  }

  @override
  Future<String> promotePart(String recordId) async {
    parts.remove(recordId);
    final path = '/private/$recordId.mp4';
    files.add(path);
    return path;
  }

  @override
  Future<void> removeFile(String path) async => files.remove(path);

  @override
  Future<void> removePart(String recordId) async => parts.remove(recordId);

  @override
  Future<void> save(List<LocalDownloadRecord> records) async {
    this.records = [...records];
  }
}

class _Sink implements LocalDownloadByteSink {
  _Sink(this.bytes);
  final List<int> bytes;

  @override
  Future<void> add(List<int> value) async => bytes.addAll(value);

  @override
  Future<void> close() async {}
}

class _ControlledTransport implements DownloadTransport {
  final started = Completer<void>();
  final release = Completer<void>();
  final finished = Completer<void>();

  @override
  Future<DownloadTransferResult> transfer({
    required Uri uri,
    required LocalDownloadByteSink sink,
    required DownloadCancellation cancellation,
    required DownloadProgress onProgress,
    int startOffset = 0,
  }) async {
    await sink.add([1]);
    onProgress(1, 2);
    started.complete();
    await release.future;
    cancellation.throwIfCancelled();
    await sink.add([2]);
    onProgress(2, 2);
    finished.complete();
    return const DownloadTransferResult(bytesReceived: 2, totalBytes: 2);
  }
}
