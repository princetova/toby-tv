import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/admin/application/admin_controller.dart';
import 'package:toby_tv/features/admin/data/admin_caption_upload.dart';
import 'package:toby_tv/features/admin/data/admin_repository.dart';
import 'package:toby_tv/features/admin/domain/admin_models.dart';
import 'package:toby_tv/features/admin/presentation/admin_captions_panel.dart';

void main() {
  testWidgets('admin attaches a real caption and refreshes its Mux state', (
    tester,
  ) async {
    final repository = _Repository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminRepositoryProvider.overrideWithValue(repository),
          adminCaptionPickerProvider.overrideWithValue(_Picker()),
          adminCaptionUploadClientProvider.overrideWithValue(_Uploader()),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(
            body: SingleChildScrollView(
              child: AdminCaptionsPanel(titleId: 'title-a', editable: true),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No subtitle tracks are attached.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('admin-caption-choose')));
    await tester.pumpAndSettle();
    expect(find.text('english.srt'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('admin-caption-upload')));
    await tester.pumpAndSettle();

    expect(repository.createCalls, 1);
    expect(repository.completeCalls, 1);
    expect(find.textContaining('English · preparing'), findsOneWidget);
  });

  testWidgets(
    'caption status failure stays distinct from missing READY media',
    (tester) async {
      final repository = _Repository()..failList = true;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [adminRepositoryProvider.overrideWithValue(repository)],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const Scaffold(
              body: AdminCaptionsPanel(titleId: 'title-a', editable: false),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Movie media is ready, but subtitle status is unavailable.'),
        findsOneWidget,
      );
      expect(find.text('Refresh status'), findsOneWidget);
    },
  );

  testWidgets('keeps subtitle controls disabled until movie media is ready', (
    tester,
  ) async {
    final repository = _Repository()..media = null;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [adminRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(
            body: AdminCaptionsPanel(titleId: 'title-a', editable: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Subtitles require READY movie media'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('admin-caption-upload')),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('ready captions expose replacement and removal controls', (
    tester,
  ) async {
    final repository = _Repository()
      ..tracks.add(
        const AdminCaptionTrack(
          id: 'caption-a',
          mediaAssetId: 'asset-a',
          languageCode: 'en',
          displayLabel: 'English',
          status: AdminCaptionStatus.ready,
        ),
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [adminRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(
            body: AdminCaptionsPanel(titleId: 'title-a', editable: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('English · ready'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('admin-caption-replace-caption-a')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('admin-caption-remove-caption-a')),
      findsOneWidget,
    );
  });

  testWidgets('replacement keeps one English track and shows preparing', (
    tester,
  ) async {
    final repository = _Repository()
      ..tracks.add(
        const AdminCaptionTrack(
          id: 'caption-a',
          mediaAssetId: 'asset-a',
          languageCode: 'en',
          displayLabel: 'English',
          status: AdminCaptionStatus.ready,
        ),
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminRepositoryProvider.overrideWithValue(repository),
          adminCaptionPickerProvider.overrideWithValue(_Picker()),
          adminCaptionUploadClientProvider.overrideWithValue(_Uploader()),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(
            body: AdminCaptionsPanel(titleId: 'title-a', editable: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('admin-caption-replace-caption-a')),
    );
    await tester.pumpAndSettle();
    expect(find.text('english.srt'), findsOneWidget);
    expect(find.textContaining('Replacing English.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('admin-caption-upload')));
    await tester.pumpAndSettle();

    expect(repository.replacementCreateCalls, 1);
    expect(repository.replacementCompleteCalls, 1);
    expect(repository.tracks, hasLength(1));
    expect(find.textContaining('English · preparing'), findsOneWidget);
  });

  testWidgets('removing a subtitle does not alter ready movie media', (
    tester,
  ) async {
    final repository = _Repository()
      ..tracks.add(
        const AdminCaptionTrack(
          id: 'caption-a',
          mediaAssetId: 'asset-a',
          languageCode: 'en',
          displayLabel: 'English',
          status: AdminCaptionStatus.ready,
        ),
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [adminRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(
            body: AdminCaptionsPanel(titleId: 'title-a', editable: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('admin-caption-remove-caption-a')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Remove'),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.removeCalls, 1);
    expect(repository.media?.state, AdminMediaIngestionState.ready);
    expect(find.text('No subtitle tracks are attached.'), findsOneWidget);
  });

  testWidgets(
    'episode captions use the episode media and never the series parent',
    (tester) async {
      final repository = _EpisodeRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminRepositoryProvider.overrideWithValue(repository),
            adminCaptionPickerProvider.overrideWithValue(_Picker()),
            adminCaptionUploadClientProvider.overrideWithValue(_Uploader()),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const Scaffold(
              body: AdminCaptionsPanel(
                titleId: 'series-a',
                seasonId: 'season-a',
                episodeId: 'episode-one',
                episodeLabel: 'S1 E1 · Dream',
                editable: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Episode subtitles'), findsOneWidget);
      expect(find.text('S1 E1 · Dream'), findsOneWidget);
      expect(repository.currentEpisodeCalls, 1);
      expect(repository.movieMediaCalls, 0);

      await tester.tap(find.byKey(const ValueKey('admin-caption-choose')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('admin-caption-upload')));
      await tester.pumpAndSettle();

      expect(repository.episodeCreateCalls, 1);
      expect(repository.episodeCompleteCalls, 1);
      expect(repository.lastEpisode, ('series-a', 'season-a', 'episode-one'));
    },
  );
}

class _Picker implements AdminCaptionPicker {
  @override
  Future<PickedAdminCaption?> pickCaption() async => PickedAdminCaption(
    name: 'english.srt',
    bytes: Uint8List.fromList([49, 10, 48, 48]),
    mimeType: 'application/x-subrip',
  );
}

class _Uploader implements AdminCaptionUploadClient {
  @override
  Future<void> upload({
    required PickedAdminCaption caption,
    required Uri uploadUrl,
    required Map<String, String> headers,
    required void Function(double progress) onProgress,
  }) async {
    onProgress(1);
  }
}

class _Repository extends Fake implements AdminRepository {
  bool failList = false;
  AdminMediaIngestionJob? media = AdminMediaIngestionJob(
    id: 'media-a',
    titleId: 'title-a',
    state: AdminMediaIngestionState.ready,
    uploadExpiresAt: null,
    lastErrorCode: null,
    lastErrorMessage: null,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );
  int createCalls = 0;
  int completeCalls = 0;
  int replacementCreateCalls = 0;
  int replacementCompleteCalls = 0;
  int removeCalls = 0;
  final tracks = <AdminCaptionTrack>[];

  @override
  Future<AdminMediaIngestionJob?> currentMediaIngestion(String titleId) async =>
      media;

  @override
  Future<List<AdminCaptionTrack>> captions(String titleId) async {
    if (failList) throw StateError('offline');
    return List.of(tracks);
  }

  @override
  Future<AdminCaptionUploadSession> createCaptionUploadSession(
    String titleId,
    AdminCaptionLanguage language,
    String fileName,
    String mimeType,
    int fileSizeBytes,
  ) async {
    createCalls++;
    return AdminCaptionUploadSession(
      captionTrack: const AdminCaptionTrack(
        id: 'caption-a',
        mediaAssetId: 'asset-a',
        languageCode: 'en',
        displayLabel: 'English',
        status: AdminCaptionStatus.uploading,
      ),
      uploadUrl: Uri.parse('https://storage.example.test/signed'),
      expiresAt: DateTime(2099),
      requiredHeaders: {'content-type': mimeType},
    );
  }

  @override
  Future<AdminCaptionTrack> completeCaptionUpload(
    String titleId,
    String captionTrackId,
  ) async {
    completeCalls++;
    const track = AdminCaptionTrack(
      id: 'caption-a',
      mediaAssetId: 'asset-a',
      languageCode: 'en',
      displayLabel: 'English',
      status: AdminCaptionStatus.preparing,
    );
    tracks.add(track);
    return track;
  }

  @override
  Future<AdminCaptionUploadSession> createCaptionReplacementUploadSession(
    String titleId,
    String captionTrackId,
    AdminCaptionLanguage language,
    String fileName,
    String mimeType,
    int fileSizeBytes,
  ) async {
    replacementCreateCalls++;
    return AdminCaptionUploadSession(
      captionTrack: const AdminCaptionTrack(
        id: 'caption-a',
        mediaAssetId: 'asset-a',
        languageCode: 'en',
        displayLabel: 'English',
        status: AdminCaptionStatus.ready,
        replacementStatus: AdminCaptionStatus.uploading,
      ),
      uploadUrl: Uri.parse('https://storage.example.test/signed'),
      expiresAt: DateTime(2099),
      requiredHeaders: {'content-type': mimeType},
    );
  }

  @override
  Future<AdminCaptionTrack> completeCaptionReplacement(
    String titleId,
    String captionTrackId,
  ) async {
    replacementCompleteCalls++;
    const track = AdminCaptionTrack(
      id: 'caption-a',
      mediaAssetId: 'asset-a',
      languageCode: 'en',
      displayLabel: 'English',
      status: AdminCaptionStatus.ready,
      replacementStatus: AdminCaptionStatus.preparing,
    );
    tracks
      ..clear()
      ..add(track);
    return track;
  }

  @override
  Future<void> removeCaption(String titleId, String captionTrackId) async {
    removeCalls++;
    tracks.removeWhere((track) => track.id == captionTrackId);
  }
}

class _EpisodeRepository extends _Repository
    implements AdminSeriesRepository, AdminEpisodeCaptionRepository {
  int currentEpisodeCalls = 0;
  int movieMediaCalls = 0;
  int episodeCreateCalls = 0;
  int episodeCompleteCalls = 0;
  (String, String, String)? lastEpisode;

  @override
  Future<AdminMediaIngestionJob?> currentMediaIngestion(String titleId) async {
    movieMediaCalls++;
    return media;
  }

  @override
  Future<AdminMediaIngestionJob?> currentEpisodeMediaIngestion(
    String titleId,
    String seasonId,
    String episodeId,
  ) async {
    currentEpisodeCalls++;
    lastEpisode = (titleId, seasonId, episodeId);
    return media;
  }

  @override
  Future<List<AdminCaptionTrack>> episodeCaptions(
    String titleId,
    String seasonId,
    String episodeId,
  ) async {
    lastEpisode = (titleId, seasonId, episodeId);
    return List.of(tracks);
  }

  @override
  Future<AdminCaptionUploadSession> createEpisodeCaptionUploadSession(
    String titleId,
    String seasonId,
    String episodeId,
    AdminCaptionLanguage language,
    String fileName,
    String mimeType,
    int fileSizeBytes,
  ) async {
    episodeCreateCalls++;
    lastEpisode = (titleId, seasonId, episodeId);
    return createCaptionUploadSession(
      titleId,
      language,
      fileName,
      mimeType,
      fileSizeBytes,
    );
  }

  @override
  Future<AdminCaptionTrack> completeEpisodeCaptionUpload(
    String titleId,
    String seasonId,
    String episodeId,
    String captionTrackId,
  ) async {
    episodeCompleteCalls++;
    lastEpisode = (titleId, seasonId, episodeId);
    return completeCaptionUpload(titleId, captionTrackId);
  }

  @override
  Future<AdminCaptionUploadSession>
  createEpisodeCaptionReplacementUploadSession(
    String titleId,
    String seasonId,
    String episodeId,
    String captionTrackId,
    AdminCaptionLanguage language,
    String fileName,
    String mimeType,
    int fileSizeBytes,
  ) async => createCaptionReplacementUploadSession(
    titleId,
    captionTrackId,
    language,
    fileName,
    mimeType,
    fileSizeBytes,
  );

  @override
  Future<AdminCaptionTrack> completeEpisodeCaptionReplacement(
    String titleId,
    String seasonId,
    String episodeId,
    String captionTrackId,
  ) => completeCaptionReplacement(titleId, captionTrackId);

  @override
  Future<void> removeEpisodeCaption(
    String titleId,
    String seasonId,
    String episodeId,
    String captionTrackId,
  ) => removeCaption(titleId, captionTrackId);
}
