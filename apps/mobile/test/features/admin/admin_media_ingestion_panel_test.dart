import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/admin/application/admin_controller.dart';
import 'package:toby_tv/features/admin/data/admin_media_upload.dart';
import 'package:toby_tv/features/admin/data/admin_repository.dart';
import 'package:toby_tv/features/admin/domain/admin_models.dart';
import 'package:toby_tv/features/admin/presentation/admin_media_ingestion_panel.dart';

void main() {
  testWidgets('title-bound movie media stays visible when no media exists', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminRepositoryProvider.overrideWithValue(
            _IngestionRepository(hasDraft: false),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AdminMediaIngestionPanel(titleTarget: _movieTarget),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Movie media'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('movie-media-empty-state')),
      findsOneWidget,
    );
    expect(find.text('Upload movie'), findsOneWidget);
  });

  testWidgets('published movies keep media status visible with an explanation', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminRepositoryProvider.overrideWithValue(
            _IngestionRepository(hasDraft: false),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AdminMediaIngestionPanel(
                titleTarget: _publishedMovieTarget,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Movie media'), findsOneWidget);
    expect(
      find.text(
        'Movie media cannot currently be replaced while this title is published.',
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('media-ingestion-pick-video')),
          )
          .onPressed,
      isNull,
    );
  });

  for (final state in [
    AdminMediaIngestionState.processing,
    AdminMediaIngestionState.ready,
    AdminMediaIngestionState.failed,
  ]) {
    testWidgets('title-bound movie media remains visible for $state', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminRepositoryProvider.overrideWithValue(
              _IngestionRepository(hasDraft: false, currentState: state),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: AdminMediaIngestionPanel(titleTarget: _movieTarget),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Movie media'), findsOneWidget);
      expect(
        find.text(switch (state) {
          AdminMediaIngestionState.processing => 'Processing',
          AdminMediaIngestionState.ready => 'Ready',
          AdminMediaIngestionState.failed => 'Failed safely',
          _ => throw StateError('unexpected test state'),
        }),
        findsOneWidget,
      );
      expect(
        find.text(
          state == AdminMediaIngestionState.ready
              ? 'Replace movie'
              : state == AdminMediaIngestionState.failed
              ? 'Retry movie upload'
              : 'Upload movie',
        ),
        findsOneWidget,
      );
      if (state == AdminMediaIngestionState.ready) {
        expect(
          find.text('Movie media ready. Secure signed playback is attached.'),
          findsOneWidget,
        );
      }
    });
  }

  testWidgets(
    'explains that top-level ingestion is movie-only when no movies exist',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminRepositoryProvider.overrideWithValue(
              _IngestionRepository(hasDraft: false),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: AdminMediaIngestionPanel()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'No eligible movies are available for media ingestion. Series media is uploaded from its individual episodes.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'uploads a selected draft through injected direct-upload client and reaches ready',
    (tester) async {
      final repository = _IngestionRepository(hasDraft: true);
      final uploader = _FakeUploader();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminRepositoryProvider.overrideWithValue(repository),
            adminVideoPickerProvider.overrideWithValue(_FakePicker()),
            adminDirectUploadClientProvider.overrideWithValue(uploader),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: AdminMediaIngestionPanel()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('media-ingestion-title')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Draft Demo • 2026').last);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('media-ingestion-pick-video')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('demo.mp4'), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('media-ingestion-upload')));
      await tester.pumpAndSettle();

      expect(uploader.calls, 1);
      expect(repository.createCalls, 1);
      expect(repository.markUploadingCalls, 1);
      expect(find.text('Ready'), findsOneWidget);
      expect(
        find.textContaining('Secure signed playback is attached'),
        findsOneWidget,
      );
    },
  );

  testWidgets('failed client upload exposes a safe retry path', (tester) async {
    final repository = _IngestionRepository(hasDraft: true);
    final uploader = _FakeUploader()..fail = true;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminRepositoryProvider.overrideWithValue(repository),
          adminVideoPickerProvider.overrideWithValue(_FakePicker()),
          adminDirectUploadClientProvider.overrideWithValue(uploader),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: AdminMediaIngestionPanel()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-ingestion-title')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Draft Demo • 2026').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-ingestion-pick-video')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-ingestion-upload')));
    await tester.pumpAndSettle();

    expect(repository.reportFailedCalls, 1);
    expect(find.text('Failed safely'), findsOneWidget);
    expect(find.text('Retry secure upload'), findsOneWidget);
  });

  testWidgets(
    'restored uploading state is shown as interrupted without fake progress',
    (tester) async {
      final repository = _IngestionRepository(
        hasDraft: true,
        currentState: AdminMediaIngestionState.uploading,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [adminRepositoryProvider.overrideWithValue(repository)],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: AdminMediaIngestionPanel()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-ingestion-title')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Draft Demo • 2026').last);
      await tester.pumpAndSettle();

      expect(find.text('Upload interrupted'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.textContaining('Refresh checks Mux'), findsOneWidget);
    },
  );

  testWidgets('successful refresh clears an older status error', (
    tester,
  ) async {
    final repository = _IngestionRepository(
      hasDraft: true,
      currentState: AdminMediaIngestionState.failed,
      refreshFailuresRemaining: 1,
      refreshedState: AdminMediaIngestionState.ready,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [adminRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: AdminMediaIngestionPanel()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-ingestion-title')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Draft Demo • 2026').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Refresh status'));
    await tester.tap(find.text('Refresh status'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Status refresh failed'), findsOneWidget);

    await tester.ensureVisible(find.text('Refresh status'));
    await tester.tap(find.text('Refresh status'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Status refresh failed'), findsNothing);
    expect(find.text('Ready'), findsOneWidget);
    expect(
      find.textContaining('Secure signed playback is attached'),
      findsOneWidget,
    );
  });
}

const _titleId = '30000000-0000-4000-8000-000000000001';
const _ingestionId = '40000000-0000-4000-8000-000000000001';
const _movieTarget = AdminCatalogueItem(
  id: _titleId,
  title: 'War Machine',
  kind: 'MOVIE',
  releaseYear: 2026,
  state: 'DRAFT',
  rightsStatus: 'APPROVED',
);
const _publishedMovieTarget = AdminCatalogueItem(
  id: _titleId,
  title: 'War Machine',
  kind: 'MOVIE',
  releaseYear: 2026,
  state: 'PUBLISHED',
  rightsStatus: 'APPROVED',
);

AdminMediaIngestionJob _job(AdminMediaIngestionState state) =>
    AdminMediaIngestionJob(
      id: _ingestionId,
      titleId: _titleId,
      state: state,
      uploadExpiresAt: DateTime.utc(2026, 8, 12, 1),
      lastErrorCode: null,
      lastErrorMessage: null,
      createdAt: DateTime.utc(2026, 8, 12),
      updatedAt: DateTime.utc(2026, 8, 12),
    );

class _FakePicker implements AdminVideoPicker {
  @override
  Future<PickedAdminVideo?> pickVideo() async => PickedAdminVideo(
    name: 'demo.mp4',
    size: 4,
    openRead: () => Stream<List<int>>.fromIterable(const [
      <int>[1, 2, 3, 4],
    ]),
  );
}

class _FakeUploader implements AdminDirectUploadClient {
  int calls = 0;
  bool fail = false;
  @override
  Future<void> upload({
    required PickedAdminVideo video,
    required Uri uploadUrl,
    required AdminUploadCancellation cancellation,
    required void Function(double progress) onProgress,
  }) async {
    calls += 1;
    if (fail) throw const HttpExceptionForAdminUpload();
    onProgress(0.5);
    onProgress(1);
  }
}

class _IngestionRepository implements AdminRepository {
  _IngestionRepository({
    required this.hasDraft,
    this.currentState,
    this.refreshedState = AdminMediaIngestionState.ready,
    this.refreshFailuresRemaining = 0,
  });
  final bool hasDraft;
  final AdminMediaIngestionState? currentState;
  final AdminMediaIngestionState refreshedState;
  int refreshFailuresRemaining;
  int createCalls = 0;
  int markUploadingCalls = 0;
  int reportFailedCalls = 0;

  @override
  Future<List<AdminCatalogueItem>> catalogue({
    String? query,
    String? state,
  }) async {
    if (state == 'DRAFT' && hasDraft) {
      return const [
        AdminCatalogueItem(
          id: _titleId,
          title: 'Draft Demo',
          kind: 'MOVIE',
          releaseYear: 2026,
          state: 'DRAFT',
          rightsStatus: 'MISSING',
        ),
      ];
    }
    return const [];
  }

  @override
  Future<String> createTitle(Map<String, dynamic> input) =>
      throw UnimplementedError();

  @override
  Future<AdminMediaIngestionJob?> currentMediaIngestion(String titleId) async =>
      currentState == null ? null : _job(currentState!);

  @override
  Future<AdminMediaUploadSession> createMediaIngestion(String titleId) async {
    createCalls += 1;
    return AdminMediaUploadSession(
      ingestionId: _ingestionId,
      state: AdminMediaIngestionState.created,
      uploadId: 'safe-upload-id',
      uploadUrl: Uri.parse('https://upload.example.test/temporary'),
      uploadExpiresAt: DateTime.utc(2026, 8, 12, 1),
    );
  }

  @override
  Future<AdminMediaIngestionJob> markMediaUploading(String ingestionId) async {
    markUploadingCalls += 1;
    return _job(AdminMediaIngestionState.uploading);
  }

  @override
  Future<AdminMediaIngestionJob> mediaIngestion(String ingestionId) async {
    if (refreshFailuresRemaining > 0) {
      refreshFailuresRemaining -= 1;
      throw StateError('safe test failure');
    }
    return _job(refreshedState);
  }

  @override
  Future<AdminMediaIngestionJob> reportMediaUploadFailed(
    String ingestionId,
  ) async {
    reportFailedCalls += 1;
    return _job(AdminMediaIngestionState.failed);
  }

  @override
  Future<AdminMediaIngestionJob> cancelMediaIngestion(
    String ingestionId,
  ) async => _job(AdminMediaIngestionState.cancelled);

  @override
  Future<AdminMediaUploadSession> retryMediaIngestion(String ingestionId) =>
      createMediaIngestion(_titleId);

  @override
  Future<AdminDashboard> dashboard() async => throw UnimplementedError();
  @override
  Future<AdminTitleDetail> detail(String titleId) async =>
      throw UnimplementedError();
  @override
  Future<List<AdminAuditEvent>> audit(String titleId) async => const [];
  @override
  Future<void> updateMetadata(
    String titleId,
    Map<String, dynamic> input,
  ) async {}
  @override
  Future<void> updateComingSoon(
    String titleId,
    Map<String, dynamic> input,
  ) async {}
  @override
  Future<void> createEvidence(
    String titleId,
    Map<String, dynamic> input,
  ) async {}
  @override
  Future<void> updateEvidence(
    String evidenceId,
    Map<String, dynamic> input,
  ) async {}
  @override
  Future<void> action(
    String titleId,
    String action, [
    Map<String, dynamic> input = const {},
  ]) async {}

  @override
  Future<AdminArtworkUploadSession> createArtworkUploadSession(
    String titleId,
    AdminArtworkType type,
    String mimeType,
    int fileSizeBytes,
  ) => throw UnimplementedError();

  @override
  Future<AdminCatalogueArtwork> completeArtworkUpload(
    String titleId,
    AdminArtworkType type,
    String storageKey,
  ) => throw UnimplementedError();

  @override
  Future<void> removeArtwork(String titleId, AdminArtworkType type) =>
      throw UnimplementedError();

  @override
  Future<List<AdminCaptionTrack>> captions(String titleId) async => const [];

  @override
  Future<AdminCaptionUploadSession> createCaptionUploadSession(
    String titleId,
    AdminCaptionLanguage language,
    String fileName,
    String mimeType,
    int fileSizeBytes,
  ) => throw UnimplementedError();

  @override
  Future<AdminCaptionTrack> completeCaptionUpload(
    String titleId,
    String captionTrackId,
  ) => throw UnimplementedError();

  @override
  Future<AdminCaptionUploadSession> createCaptionReplacementUploadSession(
    String titleId,
    String captionTrackId,
    AdminCaptionLanguage language,
    String fileName,
    String mimeType,
    int fileSizeBytes,
  ) => throw UnimplementedError();

  @override
  Future<AdminCaptionTrack> completeCaptionReplacement(
    String titleId,
    String captionTrackId,
  ) => throw UnimplementedError();

  @override
  Future<void> removeCaption(String titleId, String captionTrackId) =>
      throw UnimplementedError();
}
