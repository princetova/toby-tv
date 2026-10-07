import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/admin/application/admin_controller.dart';
import 'package:toby_tv/features/admin/data/admin_repository.dart';
import 'package:toby_tv/features/admin/domain/admin_models.dart';
import 'package:toby_tv/features/admin/presentation/admin_title_editor_screen.dart';

void main() {
  testWidgets(
    'keeps successful evidence creation successful when the follow-up refresh fails',
    (tester) async {
      final repository = _RefreshFailingAdminRepository();
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();

      // The title editor is a scrollable screen. On the test viewport the
      // Rights panel is initially below the fold, so make the actual button
      // visible before tapping instead of assuming it is hit-testable.
      final addEvidence = find.widgetWithText(OutlinedButton, 'Add evidence');
      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await tester.pumpAndSettle();
      await tester.tap(addEvidence.hitTestable());
      await tester.pumpAndSettle();
      final fields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      );
      expect(fields, findsNWidgets(7));
      await tester.enterText(fields.at(0), 'Example Licensor');
      await tester.enterText(fields.at(1), 'SVOD');
      await tester.enterText(fields.at(5), 'internal-rights-record-1');

      final save = find.text('Save evidence');
      await tester.tap(save);
      // A second tap while the first submission is being detached must not
      // create a duplicate rights record.
      await tester.tap(save, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(repository.createEvidenceCalls, 1);
      expect(
        find.text(
          'Saved successfully, but the latest data could not be refreshed.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('The action could not be completed. Check your connection and try again.'),
        findsNothing,
      );
    },
  );
}

Widget _app(_RefreshFailingAdminRepository repository) => ProviderScope(
  overrides: [
    adminRepositoryProvider.overrideWithValue(repository),
    adminSeriesRepositoryProvider.overrideWithValue(_SeriesRepository()),
  ],
  child: MaterialApp(
    theme: AppTheme.dark,
    home: const AdminTitleEditorScreen(
      titleId: 'title-1',
      role: AdminRole.contentAdmin,
    ),
  ),
);

class _RefreshFailingAdminRepository extends Fake implements AdminRepository {
  int detailCalls = 0;
  int createEvidenceCalls = 0;

  @override
  Future<AdminTitleDetail> detail(String titleId) async {
    detailCalls++;
    if (detailCalls > 1) throw StateError('refresh unavailable');
    return const AdminTitleDetail(
      id: 'title-1',
      kind: 'SERIES',
      title: 'Blue Lock',
      synopsis: 'A series.',
      releaseYear: 2022,
      maturityRating: 'TV-14',
      runtimeMinutes: null,
      genres: ['Anime'],
      state: 'DRAFT',
      evidence: [],
      artwork: [],
    );
  }

  @override
  Future<List<AdminAuditEvent>> audit(String titleId) async => const [];

  @override
  Future<void> createEvidence(
    String titleId,
    Map<String, dynamic> input,
  ) async {
    createEvidenceCalls++;
  }
}

class _SeriesRepository extends Fake implements AdminSeriesRepository {
  @override
  Future<List<AdminSeason>> seasons(String titleId) async => const [];
}
