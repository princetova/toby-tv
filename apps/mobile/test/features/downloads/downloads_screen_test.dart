import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/downloads/application/download_session_controller.dart';
import 'package:toby_tv/features/downloads/application/local_download_manager.dart';
import 'package:toby_tv/features/downloads/data/download_session_repository.dart';
import 'package:toby_tv/features/downloads/data/download_transport.dart';
import 'package:toby_tv/features/downloads/data/local_download_store.dart';
import 'package:toby_tv/features/downloads/domain/download_diagnostics.dart';
import 'package:toby_tv/features/downloads/domain/download_session.dart';
import 'package:toby_tv/features/downloads/domain/local_download.dart';
import 'package:toby_tv/features/downloads/presentation/offline_movie_player_screen.dart';
import 'package:toby_tv/features/downloads/presentation/offline_playback_driver.dart';
import 'package:toby_tv/features/profile/presentation/downloads_screen.dart';
import 'package:toby_tv/features/product/application/local_preferences.dart';

const titleId = '10000000-0000-4000-8000-000000000001';
const downloadOwner = LocalDownloadOwnerScope(accountId: 'account-a');

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  for (final quality in [DownloadQuality.p480, DownloadQuality.p720]) {
    testWidgets('${quality.label} completed playback stays local-only', (
      tester,
    ) async {
      final path = '/private/offline/movie.mp4';
      final store = _MemoryStore(
        records: [completeRecord(path, quality: quality)],
        existingPaths: {path},
      );
      final driver = _OfflineDriver();
      final sessions = _Sessions(readySession());
      await tester.pumpWidget(
        _app(
          store,
          DownloadsScreen(offlineDriverFactory: (_) => driver),
          sessions: sessions,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('downloads-hero')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('downloads-storage-total')),
        findsOneWidget,
      );
      expect(find.text('Offline Test Movie'), findsOneWidget);
      expect(find.textContaining(quality.label), findsOneWidget);
      expect(find.text('Available offline'), findsOneWidget);

      final playButton = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Play'),
      );
      playButton.onPressed!();
      playButton.onPressed!();
      for (var index = 0; index < 12; index++) {
        await tester.pump(const Duration(milliseconds: 40));
      }

      expect(find.byType(OfflineMoviePlayerScreen), findsOneWidget);
      expect(driver.initializeCalls, 1);
      await tester.tap(find.byKey(const ValueKey('offline-player-play-pause')));
      await tester.pump(const Duration(milliseconds: 350));
      expect(driver.playCalls, 1);
      expect(driver.pauseCalls, 1);
      expect(
        sessions.requests,
        0,
        reason: 'completed offline playback must not request authorization',
      );
    });
  }

  testWidgets('missing completed file is never labelled available offline', (
    tester,
  ) async {
    final store = _MemoryStore(records: [completeRecord('/missing/movie.mp4')]);
    await tester.pumpWidget(_app(store, const DownloadsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Available offline'), findsNothing);
    expect(find.textContaining('missing'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets(
    'a completed episode keeps its series and episode identity offline',
    (tester) async {
      const path = '/private/offline/episode-1.mp4';
      final store = _MemoryStore(
        records: [
          completeRecord(
            path,
            episodeId: 'episode-1',
            seriesTitle: 'The Crown',
            seasonNumber: 1,
            episodeNumber: 1,
          ),
        ],
        existingPaths: {path},
      );
      final driver = _OfflineDriver();
      await tester.pumpWidget(
        _app(store, DownloadsScreen(offlineDriverFactory: (_) => driver)),
      );
      await tester.pumpAndSettle();

      expect(find.text('The Crown • S1 E1'), findsOneWidget);
      final play = find.text('Play');
      await tester.ensureVisible(play);
      await tester.pump();
      await tester.tap(play);
      for (var index = 0; index < 12; index++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(driver.initializeCalls, 1);
    },
  );

  testWidgets(
    'completed card shares and retains one playability check across rebuilds',
    (tester) async {
      const path = '/private/offline/movie.mp4';
      final store = _MemoryStore(
        records: [completeRecord(path)],
        existingPaths: {path},
      );
      final rebuild = ValueNotifier<int>(0);
      addTearDown(rebuild.dispose);

      await tester.pumpWidget(
        _app(
          store,
          ValueListenableBuilder<int>(
            valueListenable: rebuild,
            builder: (_, _, _) => const DownloadsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        store.fileExistsCalls,
        2,
        reason:
            'one manifest reconciliation plus one shared card check are expected',
      );

      rebuild.value += 1;
      await tester.pumpAndSettle();
      expect(store.fileExistsCalls, 2);
      expect(find.text('Available offline'), findsOneWidget);
    },
  );

  testWidgets('Downloads exposes the owner-scoped Storage screen', (
    tester,
  ) async {
    const path = '/private/offline/movie.mp4';
    final store = _MemoryStore(
      records: [completeRecord(path)],
      existingPaths: {path},
    );
    await tester.pumpWidget(_app(store, const DownloadsScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('downloads-open-storage')));
    await tester.pumpAndSettle();

    expect(find.text('TOBY TV Storage'), findsOneWidget);
    expect(find.textContaining('720p'), findsWidgets);
  });

  testWidgets('another account cannot see or play an existing local download', (
    tester,
  ) async {
    const otherOwner = LocalDownloadOwnerScope(accountId: 'account-b');
    const path = '/private/offline/account-a-movie.mp4';
    final store = _MemoryStore(
      records: [completeRecord(path)],
      existingPaths: {path},
    );

    await tester.pumpWidget(
      _app(store, const DownloadsScreen(), owner: otherOwner),
    );
    await tester.pumpAndSettle();

    expect(find.text('Offline Test Movie'), findsNothing);
    expect(find.text('Play'), findsNothing);
    expect(find.text('No downloaded titles'), findsOneWidget);
  });

  testWidgets('failed item retries from zero and delete removes its record', (
    tester,
  ) async {
    final store = _MemoryStore(records: [failedRecord()]);
    await tester.pumpWidget(_app(store, const DownloadsScreen()));
    await tester.pumpAndSettle();

    expect(find.textContaining('interrupted'), findsOneWidget);
    expect(find.text('Debug: TRANSFER_HTTP_403'), findsOneWidget);
    expect(
      find.text('Detail: ClientException: Connection closed'),
      findsOneWidget,
    );
    final retry = find.text('Retry');
    await tester.ensureVisible(retry);
    await tester.pump();
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(find.text('Available offline'), findsOneWidget);
    expect(find.textContaining('Debug:'), findsNothing);

    final delete = find.text('Delete');
    await tester.ensureVisible(delete);
    await tester.pump();
    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(find.text('Remove download?'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('No downloaded titles'), findsOneWidget);
    expect(store.records, isEmpty);
  });

  testWidgets('unknown download size is shown as preparing, never 0 B', (
    tester,
  ) async {
    final store = _MemoryStore(records: [failedRecord()]);
    await tester.pumpWidget(_app(store, const DownloadsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('720p • Preparing download'), findsOneWidget);
    expect(find.text('720p • 0 B'), findsNothing);
  });
}

Widget _app(
  LocalDownloadStore store,
  Widget child, {
  _Sessions? sessions,
  LocalDownloadOwnerScope owner = downloadOwner,
}) => ProviderScope(
  overrides: [
    localDownloadOwnerScopeProvider.overrideWithValue(owner),
    localDownloadStoreProvider.overrideWithValue(store),
    downloadSessionRepositoryProvider.overrideWithValue(
      sessions ?? _Sessions(readySession()),
    ),
    downloadTransportProvider.overrideWithValue(_Transport()),
    downloadProgressThrottleProvider.overrideWithValue(Duration.zero),
    localPreferenceStoreProvider.overrideWithValue(_MemoryPreferences()),
  ],
  child: MaterialApp(theme: AppTheme.dark, home: child),
);

LocalDownloadRecord completeRecord(
  String path, {
  DownloadQuality quality = DownloadQuality.p720,
  String? episodeId,
  String? seriesTitle,
  int? seasonNumber,
  int? episodeNumber,
}) => LocalDownloadRecord(
  id: episodeId == null
      ? LocalDownloadRecord.ownedId(downloadOwner, titleId, quality)
      : '${downloadOwner.storageNamespace}:${LocalDownloadRecord.stableEpisodeId(episodeId, quality)}',
  titleId: titleId,
  title: 'Offline Test Movie',
  quality: quality,
  status: LocalDownloadStatus.complete,
  progress: 1,
  bytesReceived: 3,
  totalBytes: 3,
  localFilePath: path,
  createdAt: DateTime.utc(2026),
  ownerAccountId: downloadOwner.accountId,
  episodeId: episodeId,
  seriesTitle: seriesTitle,
  seasonNumber: seasonNumber,
  episodeNumber: episodeNumber,
  completedAt: DateTime.utc(2026),
);

LocalDownloadRecord failedRecord() => LocalDownloadRecord(
  id: LocalDownloadRecord.ownedId(downloadOwner, titleId, DownloadQuality.p720),
  titleId: titleId,
  title: 'Offline Test Movie',
  quality: DownloadQuality.p720,
  status: LocalDownloadStatus.failed,
  progress: 0,
  bytesReceived: 0,
  createdAt: DateTime.utc(2026),
  ownerAccountId: downloadOwner.accountId,
  failureMessage: 'Download interrupted. Retry to start again.',
  failureCode: DownloadFailureCode.transferHttp403,
  failureDetail: 'ClientException: Connection closed',
);

DownloadSession readySession() => DownloadSession(
  status: DownloadSessionStatus.ready,
  quality: DownloadQuality.p720,
  message: 'Ready',
  downloadUri: Uri.parse(
    'https://stream.mux.com/protected/720p.mp4?token=unit-test-token',
  ),
  expiresAt: DateTime.now().add(const Duration(hours: 1)),
);

class _MemoryStore implements LocalDownloadStore {
  _MemoryStore({List<LocalDownloadRecord>? records, Set<String>? existingPaths})
    : records = [...?records],
      existingPaths = {...?existingPaths};

  List<LocalDownloadRecord> records;
  final Set<String> existingPaths;
  final Map<String, List<int>> parts = {};
  var fileExistsCalls = 0;

  @override
  bool get supported => true;

  @override
  Future<bool> fileExists(String path) async {
    fileExistsCalls += 1;
    return existingPaths.contains(path);
  }

  @override
  Future<int?> fileLength(String path) async =>
      existingPaths.contains(path) ? 3 : null;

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
    final path = '/private/offline/$recordId.mp4';
    parts.remove(recordId);
    existingPaths.add(path);
    return path;
  }

  @override
  Future<void> removeFile(String path) async => existingPaths.remove(path);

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

class _Sessions implements DownloadSessionRepository {
  _Sessions(this.session);
  final DownloadSession session;
  var requests = 0;

  @override
  Future<DownloadSession> create({
    String? titleId,
    String? episodeId,
    required DownloadQuality quality,
  }) async {
    requests += 1;
    return session;
  }
}

class _Transport implements DownloadTransport {
  @override
  Future<DownloadTransferResult> transfer({
    required Uri uri,
    required LocalDownloadByteSink sink,
    required DownloadCancellation cancellation,
    required DownloadProgress onProgress,
    int startOffset = 0,
  }) async {
    await sink.add([1, 2, 3]);
    onProgress(3, 3);
    return const DownloadTransferResult(bytesReceived: 3, totalBytes: 3);
  }
}

class _OfflineDriver extends OfflinePlaybackDriver {
  var initializeCalls = 0;
  var playCalls = 0;
  var pauseCalls = 0;
  final speedValues = <double>[];
  var _snapshot = const OfflinePlaybackSnapshot();

  @override
  OfflinePlaybackSnapshot get snapshot => _snapshot;

  @override
  Widget buildVideo() => const ColoredBox(color: Colors.black);

  @override
  Future<void> close() async {}

  @override
  Future<void> initialize() async {
    initializeCalls += 1;
    _snapshot = const OfflinePlaybackSnapshot(
      initialized: true,
      duration: Duration(minutes: 10),
    );
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    pauseCalls += 1;
    _snapshot = OfflinePlaybackSnapshot(
      initialized: true,
      playing: false,
      duration: _snapshot.duration,
    );
    notifyListeners();
  }

  @override
  Future<void> play() async {
    playCalls += 1;
    _snapshot = OfflinePlaybackSnapshot(
      initialized: true,
      playing: true,
      duration: _snapshot.duration,
    );
    notifyListeners();
  }

  @override
  Future<void> seekTo(Duration position) async {}

  @override
  Future<void> setPlaybackSpeed(double speed) async {
    speedValues.add(speed);
  }
}

class _MemoryPreferences implements LocalPreferenceStore {
  final strings = <String, String>{};

  @override
  Future<bool?> getBool(String key) async => null;

  @override
  Future<String?> getString(String key) async => strings[key];

  @override
  Future<Set<String>> getStringSet(String key) async => const {};

  @override
  Future<void> setBool(String key, bool value) async {}

  @override
  Future<void> setString(String key, String value) async =>
      strings[key] = value;

  @override
  Future<void> setStringSet(String key, Set<String> value) async {}
}
