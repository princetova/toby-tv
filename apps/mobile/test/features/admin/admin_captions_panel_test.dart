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
              child: AdminCaptionsPanel(
                titleId: 'title-a',
                editable: true,
              ),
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

  testWidgets('caption status failure stays distinct from missing READY media', (
    tester,
  ) async {
    final repository = _Repository()..failList = true;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [adminRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(
            body: AdminCaptionsPanel(
              titleId: 'title-a',
              editable: false,
            ),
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
  });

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
            body: AdminCaptionsPanel(
              titleId: 'title-a',
              editable: true,
            ),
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
      tester.widget<FilledButton>(
        find.byKey(const ValueKey('admin-caption-upload')),
      ).onPressed,
      isNull,
    );
  });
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
}
