import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/admin/application/admin_controller.dart';
import 'package:toby_tv/features/admin/data/admin_repository.dart';
import 'package:toby_tv/features/admin/domain/admin_models.dart';
import 'package:toby_tv/features/admin/presentation/admin_dashboard_screen.dart';
import 'package:toby_tv/features/admin/presentation/admin_title_editor_screen.dart';
import 'package:toby_tv/features/profile/presentation/more_sheet.dart';

void main() {
  testWidgets('admin entry is omitted unless server access was confirmed', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: MoreSheet())),
    );
    expect(find.text('Admin'), findsNothing);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: MoreSheet(showAdmin: true))),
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
      await tester.drag(find.byType(ListView), const Offset(0, -750));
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

    expect(find.byType(DataTable), findsOneWidget);
    expect(find.text('Lifecycle'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('administrator can navigate to title operations', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _pumpDashboard(tester);

    await tester.scrollUntilVisible(find.text('Big Buck Bunny'), 400);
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
    await tester.drag(find.byType(ListView), const Offset(0, -1100));
    await tester.pumpAndSettle();
    expect(find.text('Immutable audit timeline'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpDashboard(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        adminRepositoryProvider.overrideWithValue(_FakeAdminRepository()),
      ],
      child: const MaterialApp(home: AdminDashboardScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

class _FakeAdminRepository implements AdminRepository {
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
  Future<AdminTitleDetail> detail(String titleId) async => AdminTitleDetail(
    id: titleId,
    title: 'Big Buck Bunny',
    synopsis: 'A licensed open movie demonstration.',
    releaseYear: 2008,
    maturityRating: 'G',
    runtimeMinutes: 10,
    state: 'PUBLISHED',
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
}
