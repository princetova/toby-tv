import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/admin/application/admin_controller.dart';
import 'package:toby_tv/features/admin/data/admin_artwork_upload.dart';
import 'package:toby_tv/features/admin/data/admin_repository.dart';
import 'package:toby_tv/features/admin/domain/admin_models.dart';
import 'package:toby_tv/features/admin/presentation/admin_artwork_panel.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';

void main() {
  testWidgets('renders poster and backdrop guidance', (tester) async {
    await _pump(tester, repository: _Repository());

    expect(find.text('POSTER'), findsOneWidget);
    expect(find.text('BACKDROP'), findsOneWidget);
    expect(find.textContaining('2:3'), findsOneWidget);
    expect(find.textContaining('16:9'), findsOneWidget);
    expect(find.byKey(const ValueKey('choose-poster')), findsOneWidget);
    expect(find.byKey(const ValueKey('choose-backdrop')), findsOneWidget);
  });

  testWidgets('shows upload failure and retries with progress to completion', (
    tester,
  ) async {
    final repository = _Repository();
    final picker = _Picker();
    final uploader = _Uploader()..fail = true;
    var changed = 0;
    await _pump(
      tester,
      repository: repository,
      picker: picker,
      uploader: uploader,
      onChanged: () => changed += 1,
    );

    final choosePoster = find.byKey(const ValueKey('choose-poster'));
    await tester.ensureVisible(choosePoster);
    await tester.tap(choosePoster);
    await tester.pumpAndSettle();
    expect(find.textContaining('poster.png'), findsOneWidget);

    final uploadPoster = find.byKey(const ValueKey('upload-poster'));
    await tester.ensureVisible(uploadPoster);
    await tester.tap(uploadPoster);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('artwork-error-poster')), findsOneWidget);

    uploader.fail = false;
    await tester.ensureVisible(uploadPoster);
    await tester.tap(uploadPoster);
    await tester.pumpAndSettle();
    expect(repository.completeCalls, 1);
    expect(uploader.progressValues, containsAllInOrder([0.4, 1.0]));
    expect(changed, 1);
    expect(
      find.byKey(
        const ValueKey(
          'catalogue-artwork-network-https://cdn.example.test/artwork.png?v=1',
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'retries an interrupted poster upload without creating duplicate completion',
    (tester) async {
      final repository = _Repository();
      final uploader = _Uploader()
        ..outcomes = [const AdminArtworkUploadFailure.networkOrCors(), null];
      await _pump(tester, repository: repository, uploader: uploader);

      final choosePoster = find.byKey(const ValueKey('choose-poster'));
      await tester.ensureVisible(choosePoster);
      await tester.tap(choosePoster);
      await tester.pumpAndSettle();

      final uploadPoster = find.byKey(const ValueKey('upload-poster'));
      await tester.ensureVisible(uploadPoster);
      await tester.tap(uploadPoster);
      await tester.pump();
      expect(
        find.byKey(const ValueKey('artwork-retrying-poster')),
        findsOneWidget,
      );

      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(uploader.calls, 2);
      expect(repository.sessionCalls, 1);
      expect(repository.completeCalls, 1);
    },
  );

  testWidgets('removes only the custom reference after confirmation', (
    tester,
  ) async {
    final repository = _Repository();
    await _pump(
      tester,
      repository: repository,
      title: _title(
        artwork: [
          AdminCatalogueArtwork(
            id: 'artwork-id',
            type: AdminArtworkType.poster,
            publicRef: '',
            mimeType: 'image/png',
            width: 1000,
            height: 1500,
            fileSizeBytes: 120000,
            version: 1,
            uploadedAt: DateTime.utc(2026),
          ),
        ],
      ),
    );

    final removePoster = find.byKey(const ValueKey('remove-poster'));
    await tester.ensureVisible(removePoster);
    await tester.tap(removePoster);
    await tester.pumpAndSettle();
    expect(find.text('Remove custom poster?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();

    expect(repository.removeCalls, 1);
    expect(find.byKey(const ValueKey('remove-poster')), findsNothing);
    expect(
      find.widgetWithText(OutlinedButton, 'Choose poster'),
      findsOneWidget,
    );
  });

  testWidgets('prevents duplicate upload activation while a request is busy', (
    tester,
  ) async {
    final repository = _Repository()..sessionGate = Completer<void>();
    await _pump(tester, repository: repository);

    await tester.tap(find.byKey(const ValueKey('choose-poster')));
    await tester.pumpAndSettle();
    final upload = find.byKey(const ValueKey('upload-poster'));
    await tester.ensureVisible(upload);
    await tester.tap(upload);
    await tester.tap(upload, warnIfMissed: false);
    await tester.pump();

    expect(repository.sessionCalls, 1);
    repository.sessionGate!.complete();
    await tester.pumpAndSettle();
    expect(repository.completeCalls, 1);
  });

  testWidgets('shows a useful error when selected artwork is invalid', (
    tester,
  ) async {
    await _pump(
      tester,
      repository: _Repository(),
      picker: _Picker()
        ..failure = const AdminArtworkUploadFailure.fileTooLarge(),
    );

    await tester.tap(find.byKey(const ValueKey('choose-poster')));
    await tester.pumpAndSettle();

    expect(find.text('Choose an image smaller than 10 MB.'), findsOneWidget);
    expect(find.byKey(const ValueKey('upload-poster')), findsNothing);
  });

  testWidgets('shows a safe actionable storage configuration error', (
    tester,
  ) async {
    final repository = _Repository()..storageUnavailable = true;
    await _pump(tester, repository: repository);

    final choosePoster = find.byKey(const ValueKey('choose-poster'));
    await tester.ensureVisible(choosePoster);
    await tester.tap(choosePoster);
    await tester.pumpAndSettle();
    final uploadPoster = find.byKey(const ValueKey('upload-poster'));
    await tester.ensureVisible(uploadPoster);
    await tester.tap(uploadPoster);
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Artwork storage is not configured yet. Contact an administrator.',
      ),
      findsOneWidget,
    );
  });
}

Future<void> _pump(
  WidgetTester tester, {
  required _Repository repository,
  _Picker? picker,
  _Uploader? uploader,
  AdminTitleDetail? title,
  VoidCallback? onChanged,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        adminRepositoryProvider.overrideWithValue(repository),
        adminArtworkPickerProvider.overrideWithValue(picker ?? _Picker()),
        adminArtworkUploadClientProvider.overrideWithValue(
          uploader ?? _Uploader(),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: SingleChildScrollView(
            child: AdminArtworkPanel(
              title: title ?? _title(),
              editable: true,
              onChanged: onChanged ?? () {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

AdminTitleDetail _title({List<AdminCatalogueArtwork> artwork = const []}) =>
    AdminTitleDetail(
      id: '30000000-0000-4000-8000-000000000001',
      title: 'John Wick',
      synopsis: 'A thriller.',
      releaseYear: 2014,
      maturityRating: '18',
      runtimeMinutes: 101,
      genres: const ['Action', 'Crime', 'Thriller'],
      state: 'DRAFT',
      evidence: const [],
      artwork: artwork,
    );

class _Picker implements AdminArtworkPicker {
  AdminArtworkUploadFailure? failure;

  @override
  Future<PickedAdminArtwork?> pickArtwork() async {
    if (failure case final error?) throw error;
    return PickedAdminArtwork(
      name: 'poster.png',
      bytes: Uint8List.fromList([137, 80, 78, 71]),
      mimeType: 'image/png',
    );
  }
}

class _Uploader implements AdminArtworkUploadClient {
  bool fail = false;
  AdminArtworkUploadFailure? failure;
  List<AdminArtworkUploadFailure?>? outcomes;
  final progressValues = <double>[];
  var calls = 0;

  @override
  Future<void> upload({
    required PickedAdminArtwork artwork,
    required Uri uploadUrl,
    required Map<String, String> headers,
    required void Function(double progress) onProgress,
  }) async {
    final sequence = outcomes;
    if (sequence != null) {
      final outcome = sequence[calls++];
      if (outcome != null) throw outcome;
    }
    if (fail) throw failure ?? const AdminArtworkUploadFailure();
    for (final value in [0.4, 1.0]) {
      progressValues.add(value);
      onProgress(value);
    }
  }
}

class _Repository implements AdminRepository {
  int sessionCalls = 0;
  int completeCalls = 0;
  int removeCalls = 0;
  bool storageUnavailable = false;
  Completer<void>? sessionGate;

  @override
  Future<AdminArtworkUploadSession> createArtworkUploadSession(
    String titleId,
    AdminArtworkType type,
    String mimeType,
    int fileSizeBytes,
  ) async {
    sessionCalls += 1;
    await sessionGate?.future;
    if (storageUnavailable) {
      throw const AuthApiException(
        code: 'ARTWORK_STORAGE_UNAVAILABLE',
        message: 'Custom artwork storage is not configured yet.',
        statusCode: 503,
      );
    }
    return AdminArtworkUploadSession(
      storageKey: 'catalogue/$titleId/${type.name}/safe.png',
      uploadUrl: Uri.parse('https://storage.example.test/temporary'),
      expiresAt: DateTime.now().add(const Duration(minutes: 5)),
      requiredHeaders: {'content-type': mimeType},
    );
  }

  @override
  Future<AdminCatalogueArtwork> completeArtworkUpload(
    String titleId,
    AdminArtworkType type,
    String storageKey,
  ) async {
    completeCalls += 1;
    return AdminCatalogueArtwork(
      id: 'artwork-id',
      type: type,
      publicRef: 'https://cdn.example.test/artwork.png?v=1',
      mimeType: 'image/png',
      width: 1000,
      height: 1500,
      fileSizeBytes: 1000,
      version: 1,
      uploadedAt: DateTime.now(),
    );
  }

  @override
  Future<void> removeArtwork(String titleId, AdminArtworkType type) async {
    removeCalls += 1;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
