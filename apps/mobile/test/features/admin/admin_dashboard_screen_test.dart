import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/admin/application/admin_controller.dart';
import 'package:toby_tv/features/admin/application/admin_users_controller.dart';
import 'package:toby_tv/features/admin/data/admin_repository.dart';
import 'package:toby_tv/features/admin/data/admin_users_repository.dart';
import 'package:toby_tv/features/admin/domain/admin_models.dart';
import 'package:toby_tv/features/admin/domain/admin_users_models.dart';
import 'package:toby_tv/features/admin/presentation/admin_create_title_screen.dart';
import 'package:toby_tv/features/admin/presentation/admin_dashboard_screen.dart';
import 'package:toby_tv/features/admin/presentation/admin_title_editor_screen.dart';
import 'package:toby_tv/features/admin/presentation/admin_users_screen.dart';
import 'package:toby_tv/features/profile/presentation/more_sheet.dart';
import 'package:toby_tv/features/mood_vibes/application/mood_vibe_controller.dart';
import 'package:toby_tv/features/mood_vibes/data/mood_vibe_repository.dart';
import 'package:toby_tv/features/mood_vibes/domain/mood_vibe_models.dart';
import 'package:toby_tv/features/mood_vibes/presentation/admin_mood_vibes_screen.dart';
import '../../support/ui_capture.dart';

void main() {
  testWidgets('admin entry is omitted unless server access was confirmed', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: MoreSheet())),
      ),
    );
    expect(find.text('Admin'), findsNothing);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: MoreSheet(showAdmin: true))),
      ),
    );
    expect(find.text('Admin'), findsOneWidget);
  });

  testWidgets(
    'phone dashboard is responsive and exposes accessible summaries',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await _pumpDashboard(tester);
      await captureUi(tester, 'admin-dashboard');

      expect(find.text('Content operations'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.label == 'Total titles: 1' &&
              widget.excludeSemantics,
        ),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('Big Buck Bunny'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Big Buck Bunny'), findsOneWidget);
      expect(find.byType(DataTable), findsNothing);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );

  testWidgets('wide dashboard uses a catalogue table', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _pumpDashboard(tester);

    await tester.scrollUntilVisible(
      find.byType(DataTable),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byType(DataTable), findsOneWidget);
    expect(find.text('Lifecycle'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final testCase in [('Light', AppTheme.light), ('Dark', AppTheme.dark)]) {
    testWidgets('${testCase.$1} theme reaches the Admin dashboard surface', (
      tester,
    ) async {
      await _pumpDashboard(tester, theme: testCase.$2);
      expect(
        tester
            .widget<Scaffold>(find.byKey(const ValueKey('admin-theme-surface')))
            .backgroundColor,
        Theme.of(
          tester.element(find.byKey(const ValueKey('admin-theme-surface'))),
        ).extension<TobySemanticColors>()!.pageBackground,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('administrator can create a draft title for media ingestion', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = _FakeAdminRepository();
    await _pumpDashboard(tester, repository: repository);

    final createButton = find.byKey(const ValueKey('admin-new-title'));
    final dashboardScrollable = find
        .descendant(
          of: find.byKey(const ValueKey('admin-theme-surface')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      createButton,
      300,
      scrollable: dashboardScrollable,
    );
    await tester.ensureVisible(createButton);
    await tester.pumpAndSettle();
    await tester.tap(createButton);
    await tester.pumpAndSettle();

    expect(find.byType(AdminCreateTitleScreen), findsOneWidget);
    final createScrollable = find
        .descendant(
          of: find.byType(AdminCreateTitleScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.enterText(
      find.byKey(const ValueKey('admin-create-title')),
      'Night Run',
    );
    await tester.enterText(
      find.byKey(const ValueKey('admin-create-synopsis')),
      'A defence-demo action movie.',
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('admin-create-runtime')),
      300,
      scrollable: createScrollable,
    );
    await tester.enterText(
      find.byKey(const ValueKey('admin-create-runtime')),
      '101',
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('admin-create-genres')),
      300,
      scrollable: createScrollable,
    );
    await tester.enterText(
      find.byKey(const ValueKey('admin-create-genres')),
      'Action, Thriller',
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('admin-create-submit')),
      300,
      scrollable: createScrollable,
    );
    await tester.tap(find.byKey(const ValueKey('admin-create-submit')));
    await tester.pumpAndSettle();

    expect(repository.createdTitle, isNotNull);
    expect(repository.createdTitle!['title'], 'Night Run');
    expect(repository.createdTitle!['runtimeMinutes'], 101);
    expect(repository.createdTitle!['genres'], ['Action', 'Thriller']);
    expect(
      find.text(
        'Draft created. It is now available in Secure media ingestion.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('administrator can navigate to title operations', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _pumpDashboard(tester);

    await tester.scrollUntilVisible(
      find.text('Big Buck Bunny'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.ancestor(
        of: find.text('Big Buck Bunny'),
        matching: find.byType(ListTile),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AdminTitleEditorScreen), findsOneWidget);
    expect(find.text('Metadata'), findsOneWidget);
    expect(find.text('Rights and lifecycle'), findsOneWidget);
    expect(find.byKey(const ValueKey('admin-series-panel')), findsNothing);
    final page = find.byType(ListView);
    final artwork = find.text('Artwork');
    for (var i = 0; i < 6 && artwork.evaluate().isEmpty; i++) {
      await tester.drag(page, const Offset(0, -320));
      await tester.pumpAndSettle();
    }
    expect(artwork, findsOneWidget);

    final audit = find.text('Immutable audit timeline');
    for (var i = 0; i < 8 && audit.evaluate().isEmpty; i++) {
      await tester.drag(page, const Offset(0, -320));
      await tester.pumpAndSettle();
    }
    expect(audit, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SUPER_ADMIN can open Catalogue Discovery Mood & Vibes', (
    tester,
  ) async {
    await _pumpDashboard(tester);
    final entry = find.byKey(const ValueKey('admin-mood-vibes-entry'));
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.byType(AdminMoodVibesScreen), findsOneWidget);
    expect(find.text('Rainy Night'), findsOneWidget);
  });

  testWidgets('administrator can open the privacy-safe audience directory', (
    tester,
  ) async {
    await _pumpDashboard(tester);

    await tester.tap(find.byKey(const ValueKey('admin-users-entry')));
    await tester.pumpAndSettle();

    expect(find.byType(AdminUsersScreen), findsOneWidget);
    expect(find.text('Registered accounts'), findsOneWidget);
    expect(find.text('Audience Tester'), findsOneWidget);
  });
}

Future<void> _pumpDashboard(
  WidgetTester tester, {
  ThemeData? theme,
  AdminRepository? repository,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        adminRepositoryProvider.overrideWithValue(
          repository ?? _FakeAdminRepository(),
        ),
        adminUsersRepositoryProvider.overrideWithValue(
          _DashboardAdminUsersRepository(),
        ),
        moodVibeRepositoryProvider.overrideWithValue(
          _DashboardMoodVibeRepository(),
        ),
      ],
      child: MaterialApp(
        builder: captureBuilder,
        theme: theme ?? AppTheme.dark,
        home: const AdminDashboardScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _DashboardAdminUsersRepository implements AdminUsersRepository {
  @override
  Future<AdminUsersSummary> summary() async =>
      const AdminUsersSummary(registeredAccounts: 1, viewingProfiles: 1);

  @override
  Future<AdminUsersPage> users({
    String? query,
    String? cursor,
    int limit = 20,
  }) async => AdminUsersPage(
    items: [
      AdminUserProfile(
        id: 'audience-profile',
        profileName: 'Audience Tester',
        createdAt: DateTime.utc(2026, 10, 26),
        status: 'ACTIVE',
      ),
    ],
    nextCursor: null,
  );
}

class _DashboardMoodVibeRepository implements MoodVibeRepository {
  static const values = [
    MoodVibe(
      id: 'vibe-rain',
      emoji: '🌧️',
      label: 'Rainy Night',
      description: 'Moody stories.',
      enabled: true,
      displayOrder: 10,
    ),
  ];

  @override
  Future<List<MoodVibe>> enabledVocabulary() async => values;

  @override
  Future<MoodVibeTitlePage> titles(
    String vibeId, {
    String? cursor,
    int limit = 20,
  }) => throw UnimplementedError();

  @override
  Future<List<MoodVibe>> adminVocabulary() async => values;

  @override
  Future<MoodVibe> create({
    required String emoji,
    required String label,
    required String? description,
    required int displayOrder,
  }) => throw UnimplementedError();

  @override
  Future<MoodVibe> update(
    String vibeId, {
    required String emoji,
    required String label,
    required String? description,
    required bool enabled,
    required int displayOrder,
  }) => throw UnimplementedError();

  @override
  Future<AdminTitleMoodVibes> title(String titleId) async =>
      AdminTitleMoodVibes(
        titleId: titleId,
        vocabulary: values,
        selectedVibeIds: const {},
      );

  @override
  Future<AdminTitleMoodVibes> replaceTitle(
    String titleId,
    Set<String> vibeIds,
  ) => throw UnimplementedError();
}

class _FakeAdminRepository implements AdminRepository {
  Map<String, dynamic>? createdTitle;

  @override
  Future<AdminDashboard> dashboard() async => const AdminDashboard(
    role: AdminRole.superAdmin,
    counts: AdminCounts(
      total: 1,
      drafts: 0,
      inReview: 0,
      published: 1,
      expiringRights: 0,
    ),
  );

  @override
  Future<List<AdminCatalogueItem>> catalogue({
    String? query,
    String? state,
  }) async {
    if (state == 'DRAFT') return const [];
    return const [
      AdminCatalogueItem(
        id: '20000000-0000-4000-8000-000000000004',
        title: 'Big Buck Bunny',
        kind: 'MOVIE',
        releaseYear: 2008,
        state: 'PUBLISHED',
        rightsStatus: 'APPROVED',
      ),
    ];
  }

  @override
  Future<String> createTitle(Map<String, dynamic> input) async {
    createdTitle = input;
    return '20000000-0000-4000-8000-000000000099';
  }

  @override
  Future<AdminTitleDetail> detail(String titleId) async => AdminTitleDetail(
    id: titleId,
    title: 'Big Buck Bunny',
    synopsis: 'A licensed open movie demonstration.',
    releaseYear: 2008,
    maturityRating: 'G',
    runtimeMinutes: 10,
    genres: const ['Animation', 'Comedy'],
    state: 'PUBLISHED',
    artwork: const [],
    evidence: [
      AdminRightsEvidence(
        id: '30000000-0000-4000-8000-000000000001',
        licensor: 'Blender Foundation',
        licenceType: 'CC BY 3.0',
        territories: const ['WORLDWIDE'],
        validFrom: DateTime.utc(2026),
        validUntil: null,
        evidenceRef: 'private-reference',
        notes: null,
        status: 'APPROVED',
      ),
    ],
  );

  @override
  Future<List<AdminAuditEvent>> audit(String titleId) async => [
    AdminAuditEvent(
      id: '40000000-0000-4000-8000-000000000001',
      action: 'CATALOGUE_PUBLISHED',
      createdAt: DateTime.utc(2026, 8, 11),
      actorName: 'Development Admin',
    ),
  ];

  @override
  Future<void> action(
    String titleId,
    String action, [
    Map<String, dynamic> input = const {},
  ]) async {}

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
  Future<AdminMediaUploadSession> createMediaIngestion(String titleId) =>
      throw UnimplementedError();

  @override
  Future<AdminMediaIngestionJob?> currentMediaIngestion(String titleId) async =>
      null;

  @override
  Future<AdminMediaIngestionJob> mediaIngestion(String ingestionId) =>
      throw UnimplementedError();

  @override
  Future<AdminMediaIngestionJob> markMediaUploading(String ingestionId) =>
      throw UnimplementedError();

  @override
  Future<AdminMediaIngestionJob> reportMediaUploadFailed(String ingestionId) =>
      throw UnimplementedError();

  @override
  Future<AdminMediaIngestionJob> cancelMediaIngestion(String ingestionId) =>
      throw UnimplementedError();

  @override
  Future<AdminMediaUploadSession> retryMediaIngestion(String ingestionId) =>
      throw UnimplementedError();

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
