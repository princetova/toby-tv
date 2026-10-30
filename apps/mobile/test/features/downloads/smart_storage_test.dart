import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/downloads/application/local_download_manager.dart';
import 'package:toby_tv/features/downloads/application/smart_storage_controller.dart';
import 'package:toby_tv/features/downloads/data/download_transport.dart';
import 'package:toby_tv/features/downloads/data/local_download_store.dart';
import 'package:toby_tv/features/downloads/data/local_download_store_io.dart';
import 'package:toby_tv/features/downloads/domain/download_session.dart';
import 'package:toby_tv/features/downloads/domain/local_download.dart';
import 'package:toby_tv/features/downloads/domain/smart_storage.dart';
import 'package:toby_tv/features/downloads/presentation/smart_storage_screen.dart';
import 'package:toby_tv/features/product/application/local_preferences.dart';

const ownerA = LocalDownloadOwnerScope(accountId: 'account-a');
const ownerB = LocalDownloadOwnerScope(accountId: 'account-b');

void main() {
  test('byte formatting uses consistent binary units', () {
    expect(formatStorageBytes(842 * 1024), '842 KB');
    expect(formatStorageBytes(184 * 1024 * 1024), '184 MB');
    expect(formatStorageBytes((1.42 * 1024 * 1024 * 1024).round()), '1.42 GB');
  });

  test('watched timestamp survives manifest serialization', () {
    final watchedAt = DateTime.utc(2026, 9, 9, 12, 30);
    final original = _complete(
      ownerA,
      'movie-a',
      'Watched',
      '/safe/a.mp4',
      watchedAt: watchedAt,
    );

    final restored = LocalDownloadRecord.fromJson(original.toJson());

    expect(restored.watchedAt, watchedAt);
    expect(restored.ownerAccountId, ownerA.accountId);
  });

  test(
    'actual files and partials are measured and largest sort is stable',
    () async {
      final first = _complete(ownerA, 'movie-a', 'War Machine', '/safe/a.mp4');
      final second = _complete(ownerA, 'movie-b', 'John Wick', '/safe/b.mp4');
      final partial = _failed(ownerA, 'movie-c', 'Partial');
      final hidden = _complete(
        ownerB,
        'movie-d',
        'Private B',
        '/safe/b-private.mp4',
      );
      final store = _MemoryStore(
        records: [first, second, partial, hidden],
        files: {
          first.localFilePath!: 1500,
          second.localFilePath!: 900,
          hidden.localFilePath!: 9000,
        },
        parts: {partial.id: List<int>.filled(321, 0)},
      );
      final container = _container(store: store);
      addTearDown(container.dispose);

      final storage = await container.read(
        smartStorageControllerProvider.future,
      );

      expect(storage.downloadBytes, 2400);
      expect(storage.temporaryBytes, 321);
      expect(storage.clearableTemporaryBytes, 321);
      expect(storage.largestDownloads.map((item) => item.record.title), [
        'War Machine',
        'John Wick',
      ]);
      expect(
        storage.downloads.map((item) => item.record.title),
        isNot(contains('Private B')),
      );
    },
  );

  test('missing completed file contributes no fabricated bytes', () async {
    final missing = _complete(
      ownerA,
      'movie-a',
      'Missing',
      '/safe/missing.mp4',
    );
    final container = _container(store: _MemoryStore(records: [missing]));
    addTearDown(container.dispose);

    final storage = await container.read(smartStorageControllerProvider.future);

    expect(storage.downloadBytes, 0);
    expect(storage.largestDownloads, isEmpty);
  });

  test('default Never persists zero automatic deletion', () async {
    final watched = _complete(
      ownerA,
      'movie-a',
      'Watched',
      '/safe/a.mp4',
      watchedAt: DateTime.utc(2026, 1, 1),
    );
    final store = _MemoryStore(records: [watched], files: {'/safe/a.mp4': 500});
    final preferences = _MemoryPreferences();
    final container = _container(store: store, preferences: preferences);
    addTearDown(container.dispose);

    final storage = await container.read(smartStorageControllerProvider.future);

    expect(storage.policy, AutomaticCleanupPolicy.never);
    expect(store.records, hasLength(1));
    expect(store.files['/safe/a.mp4'], 500);
  });

  test('timed policy uses real watchedAt and is owner scoped', () async {
    final old = _complete(
      ownerA,
      'movie-old',
      'Old watched',
      '/safe/old.mp4',
      watchedAt: DateTime.now().toUtc().subtract(const Duration(days: 8)),
    );
    final recent = _complete(
      ownerA,
      'movie-recent',
      'Recent watched',
      '/safe/recent.mp4',
      watchedAt: DateTime.now().toUtc().subtract(const Duration(days: 2)),
    );
    final other = _complete(
      ownerB,
      'movie-other',
      'Other owner',
      '/safe/other.mp4',
      watchedAt: DateTime.utc(2020),
    );
    final store = _MemoryStore(
      records: [old, recent, other],
      files: {
        '/safe/old.mp4': 100,
        '/safe/recent.mp4': 200,
        '/safe/other.mp4': 300,
      },
    );
    final preferences = _MemoryPreferences()
      ..strings['downloads.cleanupPolicy.${ownerA.storageNamespace}'] =
          AutomaticCleanupPolicy.watchedAfter7Days.name;
    final container = _container(store: store, preferences: preferences);
    addTearDown(container.dispose);

    final storage = await container.read(smartStorageControllerProvider.future);

    expect(storage.downloads.map((item) => item.record.title), [
      'Recent watched',
    ]);
    expect(store.files.containsKey('/safe/old.mp4'), isFalse);
    expect(store.files.containsKey('/safe/recent.mp4'), isTrue);
    expect(store.files.containsKey('/safe/other.mp4'), isTrue);
  });

  test(
    'watched policy persists per owner and leaves unwatched downloads',
    () async {
      final watched = _complete(
        ownerA,
        'movie-watched',
        'Watched',
        '/safe/watched.mp4',
        watchedAt: DateTime.utc(2026),
      );
      final unwatched = _complete(
        ownerA,
        'movie-unwatched',
        'Unwatched',
        '/safe/unwatched.mp4',
      );
      final store = _MemoryStore(
        records: [watched, unwatched],
        files: {'/safe/watched.mp4': 100, '/safe/unwatched.mp4': 200},
      );
      final preferences = _MemoryPreferences();
      final container = _container(store: store, preferences: preferences);
      addTearDown(container.dispose);
      await container.read(smartStorageControllerProvider.future);

      await container
          .read(smartStorageControllerProvider.notifier)
          .setPolicy(AutomaticCleanupPolicy.watched);

      expect(
        preferences
            .strings['downloads.cleanupPolicy.${ownerA.storageNamespace}'],
        AutomaticCleanupPolicy.watched.name,
      );
      expect(store.files.containsKey('/safe/watched.mp4'), isFalse);
      expect(store.files.containsKey('/safe/unwatched.mp4'), isTrue);
    },
  );

  test('inactive retry partials can be explicitly cleared', () async {
    final partial = _failed(ownerA, 'movie-partial', 'Partial');
    final store = _MemoryStore(
      records: [partial],
      parts: {
        partial.id: [1, 2, 3],
      },
    );
    final container = _container(store: store);
    addTearDown(container.dispose);
    await container.read(smartStorageControllerProvider.future);

    final result = await container
        .read(smartStorageControllerProvider.notifier)
        .clearTemporaryFiles();

    expect(result.removedCount, 1);
    expect(result.freedBytes, 3);
    expect(store.parts, isEmpty);
    expect(store.records.single.bytesReceived, 0);
  });

  test('manual watched cleanup reports only successful freed bytes', () async {
    final good = _complete(
      ownerA,
      'movie-good',
      'Good',
      '/safe/good.mp4',
      watchedAt: DateTime.utc(2026),
    );
    final failing = _complete(
      ownerA,
      'movie-fail',
      'Fail',
      '/safe/fail.mp4',
      watchedAt: DateTime.utc(2026),
    );
    final store = _MemoryStore(
      records: [good, failing],
      files: {'/safe/good.mp4': 100, '/safe/fail.mp4': 400},
      failingRemovals: {'/safe/fail.mp4'},
    );
    final container = _container(store: store);
    addTearDown(container.dispose);
    await container.read(smartStorageControllerProvider.future);

    final result = await container
        .read(smartStorageControllerProvider.notifier)
        .removeWatched();

    expect(result.removedCount, 1);
    expect(result.failedCount, 1);
    expect(result.freedBytes, 100);
    expect(store.files.containsKey('/safe/fail.mp4'), isTrue);
  });

  test('active partial download is measured but never cleared', () async {
    final store = _MemoryStore();
    final transport = _BlockingTransport();
    final container = _container(store: store, transport: transport);
    addTearDown(container.dispose);
    final manager = container.read(localDownloadManagerProvider.notifier);
    await manager.initialized;
    final transfer = manager.start(
      titleId: 'movie-active',
      title: 'Active',
      quality: DownloadQuality.p720,
      authorizedSession: _readySession(),
    );
    await transport.started.future;

    final storage = await container.read(smartStorageControllerProvider.future);
    final result = await container
        .read(smartStorageControllerProvider.notifier)
        .clearTemporaryFiles();

    expect(storage.temporaryBytes, 4);
    expect(storage.clearableTemporaryBytes, 0);
    expect(result.removedCount, 0);
    expect(result.freedBytes, 0);
    expect(store.parts.values.single, hasLength(4));
    transport.release.complete();
    await transfer;
  });

  test(
    'completed-file operations reject paths outside the owned root',
    () async {
      final root = await Directory.systemTemp.createTemp('toby-storage-root-');
      final outside = await Directory.systemTemp.createTemp(
        'toby-storage-outside-',
      );
      addTearDown(() async {
        if (await root.exists()) await root.delete(recursive: true);
        if (await outside.exists()) await outside.delete(recursive: true);
      });
      final foreign = File(
        '${outside.path}${Platform.pathSeparator}foreign.mp4',
      );
      await foreign.writeAsBytes([1, 2, 3]);
      final store = IoLocalDownloadStore(root: root);

      expect(await store.fileExists(foreign.path), isFalse);
      await expectLater(store.fileLength(foreign.path), throwsStateError);
      await expectLater(store.removeFile(foreign.path), throwsStateError);
      expect(await foreign.exists(), isTrue);
    },
  );

  test('orphan partial cleanup is bounded to the current owner', () async {
    final root = await Directory.systemTemp.createTemp('toby-orphan-parts-');
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
    final store = IoLocalDownloadStore(root: root);
    final orphanA =
        '${ownerA.storageNamespace}:orphan-movie:${DownloadQuality.p720.name}';
    final orphanB =
        '${ownerB.storageNamespace}:orphan-movie:${DownloadQuality.p720.name}';
    final knownA = LocalDownloadRecord.ownedId(
      ownerA,
      'known-movie',
      DownloadQuality.p720,
    );
    for (final entry in <(String, List<int>)>[
      (orphanA, [1, 2, 3, 4, 5]),
      (orphanB, [6, 7, 8]),
      (knownA, [9, 10]),
    ]) {
      final sink = await store.openPart(entry.$1);
      await sink.add(entry.$2);
      await sink.close();
    }

    final inspected = await store.inspectOrphanParts(
      ownerStorageNamespace: ownerA.storageNamespace,
      knownRecordIds: {knownA},
    );
    final cleared = await store.clearOrphanParts(
      ownerStorageNamespace: ownerA.storageNamespace,
      knownRecordIds: {knownA},
    );

    expect(inspected.count, 1);
    expect(inspected.bytes, 5);
    expect(cleared.count, 1);
    expect(cleared.bytes, 5);
    expect(await store.partLength(orphanA), 0);
    expect(await store.partLength(orphanB), 3);
    expect(await store.partLength(knownA), 2);
  });

  test('account switch rebuilds storage without stale owner data', () async {
    final a = _complete(ownerA, 'movie-a', 'Account A Movie', '/safe/a.mp4');
    final b = _complete(ownerB, 'movie-b', 'Account B Movie', '/safe/b.mp4');
    var owner = ownerA;
    final container = ProviderContainer(
      overrides: [
        localDownloadOwnerScopeProvider.overrideWith((_) => owner),
        localDownloadStoreProvider.overrideWithValue(
          _MemoryStore(
            records: [a, b],
            files: {'/safe/a.mp4': 100, '/safe/b.mp4': 200},
          ),
        ),
        localPreferenceStoreProvider.overrideWithValue(_MemoryPreferences()),
      ],
    );
    addTearDown(container.dispose);
    expect(
      (await container.read(
        smartStorageControllerProvider.future,
      )).downloads.single.record.title,
      'Account A Movie',
    );

    owner = ownerB;
    container.invalidate(localDownloadOwnerScopeProvider);
    await Future<void>.delayed(Duration.zero);
    final switched = await container.read(
      smartStorageControllerProvider.future,
    );

    expect(switched.downloads.single.record.title, 'Account B Movie');
  });

  test(
    'authoritative completion marks only the active owner download',
    () async {
      final a = _complete(ownerA, 'shared-movie', 'A copy', '/safe/a.mp4');
      final b = _complete(ownerB, 'shared-movie', 'B copy', '/safe/b.mp4');
      final store = _MemoryStore(
        records: [a, b],
        files: {'/safe/a.mp4': 100, '/safe/b.mp4': 200},
      );
      final container = _container(store: store);
      addTearDown(container.dispose);
      final manager = container.read(localDownloadManagerProvider.notifier);
      await manager.initialized;
      final watchedAt = DateTime.utc(2026, 9, 9, 13);

      await manager.markTitleWatched('shared-movie', watchedAt: watchedAt);

      final owned = store.records.singleWhere(
        (record) => record.ownerAccountId == ownerA.accountId,
      );
      final other = store.records.singleWhere(
        (record) => record.ownerAccountId == ownerB.accountId,
      );
      expect(owned.watchedAt, watchedAt);
      expect(other.watchedAt, isNull);
    },
  );

  testWidgets('Storage UI opens from Downloads and cancel deletes nothing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final watched = _complete(
      ownerA,
      'movie-a',
      'War Machine',
      '/safe/a.mp4',
      watchedAt: DateTime.utc(2026),
    );
    final store = _MemoryStore(
      records: [watched],
      files: {'/safe/a.mp4': 1024},
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localDownloadOwnerScopeProvider.overrideWithValue(ownerA),
          localDownloadStoreProvider.overrideWithValue(store),
          localPreferenceStoreProvider.overrideWithValue(_MemoryPreferences()),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const SmartStorageScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('storage-overview-hero')), findsOneWidget);
    expect(find.text('TOBY TV Storage'), findsOneWidget);
    expect(find.text('720p • 1 KB'), findsOneWidget);
    expect(find.text('Never automatically remove downloads'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('storage-remove-watched')));
    await tester.pumpAndSettle();
    expect(find.text('Remove 1 watched download?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(store.files['/safe/a.mp4'], 1024);
  });
}

ProviderContainer _container({
  required _MemoryStore store,
  _MemoryPreferences? preferences,
  DownloadTransport? transport,
}) => ProviderContainer(
  overrides: [
    localDownloadOwnerScopeProvider.overrideWithValue(ownerA),
    localDownloadStoreProvider.overrideWithValue(store),
    localPreferenceStoreProvider.overrideWithValue(
      preferences ?? _MemoryPreferences(),
    ),
    if (transport != null)
      downloadTransportProvider.overrideWithValue(transport),
  ],
);

LocalDownloadRecord _complete(
  LocalDownloadOwnerScope owner,
  String titleId,
  String title,
  String path, {
  DateTime? watchedAt,
}) => LocalDownloadRecord(
  id: LocalDownloadRecord.ownedId(owner, titleId, DownloadQuality.p720),
  titleId: titleId,
  title: title,
  quality: DownloadQuality.p720,
  status: LocalDownloadStatus.complete,
  progress: 1,
  bytesReceived: 1,
  totalBytes: 1,
  localFilePath: path,
  createdAt: DateTime.utc(2026),
  ownerAccountId: owner.accountId,
  completedAt: DateTime.utc(2026),
  watchedAt: watchedAt,
);

LocalDownloadRecord _failed(
  LocalDownloadOwnerScope owner,
  String titleId,
  String title,
) => LocalDownloadRecord(
  id: LocalDownloadRecord.ownedId(owner, titleId, DownloadQuality.p480),
  titleId: titleId,
  title: title,
  quality: DownloadQuality.p480,
  status: LocalDownloadStatus.failed,
  progress: 0.5,
  bytesReceived: 1,
  totalBytes: 2,
  createdAt: DateTime.utc(2026),
  ownerAccountId: owner.accountId,
);

DownloadSession _readySession() => DownloadSession(
  status: DownloadSessionStatus.ready,
  quality: DownloadQuality.p720,
  message: 'Ready',
  downloadUri: Uri.parse('https://stream.mux.com/test.mp4?token=test'),
  expiresAt: DateTime.now().add(const Duration(hours: 1)),
);

class _MemoryStore implements LocalDownloadStore {
  _MemoryStore({
    List<LocalDownloadRecord>? records,
    Map<String, int>? files,
    Map<String, List<int>>? parts,
    Set<String>? failingRemovals,
  }) : records = [...?records],
       files = {...?files},
       parts = {...?parts},
       failingRemovals = {...?failingRemovals};

  List<LocalDownloadRecord> records;
  final Map<String, int> files;
  final Map<String, List<int>> parts;
  final Set<String> failingRemovals;

  @override
  bool get supported => true;

  @override
  Future<bool> fileExists(String path) async => files.containsKey(path);

  @override
  Future<int?> fileLength(String path) async => files[path];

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
    final path = '/safe/$recordId.mp4';
    files[path] = parts.remove(recordId)?.length ?? 0;
    return path;
  }

  @override
  Future<void> removeFile(String path) async {
    if (failingRemovals.contains(path)) throw StateError('delete failed');
    files.remove(path);
  }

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

class _BlockingTransport implements DownloadTransport {
  final started = Completer<void>();
  final release = Completer<void>();

  @override
  Future<DownloadTransferResult> transfer({
    required Uri uri,
    required LocalDownloadByteSink sink,
    required DownloadCancellation cancellation,
    required DownloadProgress onProgress,
    int startOffset = 0,
  }) async {
    await sink.add([1, 2, 3, 4]);
    onProgress(startOffset + 4, 8);
    started.complete();
    await Future.any([release.future, cancellation.whenCancelled]);
    cancellation.throwIfCancelled();
    await sink.add([5, 6, 7, 8]);
    return const DownloadTransferResult(bytesReceived: 8, totalBytes: 8);
  }
}

class _MemoryPreferences implements LocalPreferenceStore {
  final strings = <String, String>{};
  final bools = <String, bool>{};
  final sets = <String, Set<String>>{};

  @override
  Future<bool?> getBool(String key) async => bools[key];

  @override
  Future<String?> getString(String key) async => strings[key];

  @override
  Future<Set<String>> getStringSet(String key) async => sets[key] ?? {};

  @override
  Future<void> setBool(String key, bool value) async => bools[key] = value;

  @override
  Future<void> setString(String key, String value) async =>
      strings[key] = value;

  @override
  Future<void> setStringSet(String key, Set<String> value) async =>
      sets[key] = {...value};
}
