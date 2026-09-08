import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/admin/application/admin_controller.dart';
import 'package:toby_tv/features/admin/application/comment_reports_controller.dart';
import 'package:toby_tv/features/admin/data/admin_repository.dart';
import 'package:toby_tv/features/admin/data/comment_reports_repository.dart';
import 'package:toby_tv/features/admin/domain/admin_models.dart';
import 'package:toby_tv/features/admin/domain/comment_report_models.dart';
import 'package:toby_tv/features/admin/presentation/admin_dashboard_screen.dart';
import 'package:toby_tv/features/admin/presentation/comment_reports_screen.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';
import 'package:toby_tv/features/auth/data/firebase_auth_gateway.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';

AdminCommentReport report([
  String id = 'comment-a',
  String moderation = 'VISIBLE',
]) => AdminCommentReport(
  commentId: id,
  body: 'Reported comment text',
  moderationState: moderation,
  isReply: true,
  parentBody: 'Parent context',
  title: 'Demo movie $id',
  authorName: 'Viewer',
  reportCount: 3,
  reasons: const ['SPAM', 'HARASSMENT'],
  latestReportedAt: DateTime.utc(2026, 9, 1),
);
AdminReportPage page({
  List<AdminCommentReport>? items,
  String? cursor,
  int count = 3,
}) => AdminReportPage(
  items: items ?? [report()],
  nextCursor: cursor,
  pendingCount: count,
);

class Reports extends Fake implements CommentReportsRepository {
  int reads = 0, writes = 0;
  Future<AdminReportPage> Function(ReportFilter, String?)? onRead;
  Future<ReportActionResult> Function(String, ReportAction)? onWrite;
  @override
  Future<AdminReportPage> list(ReportFilter filter, {String? cursor}) async {
    reads++;
    return onRead == null ? page() : onRead!(filter, cursor);
  }

  @override
  Future<ReportActionResult> act(String id, ReportAction action) async {
    writes++;
    return onWrite == null
        ? ReportActionResult(
            commentId: id,
            moderationState: action == ReportAction.hide
                ? 'MODERATED'
                : 'VISIBLE',
            pendingCount: 0,
          )
        : onWrite!(id, action);
  }
}

Future<void> flush() => Future<void>.delayed(Duration.zero);
Future<ProviderContainer> loaded(Reports repository) async {
  final container = ProviderContainer(
    overrides: [
      adminAccessSessionProvider.overrideWithValue(('account-a', 'identity-a')),
      commentReportsRepositoryProvider.overrideWithValue(repository),
    ],
  );
  addTearDown(container.dispose);
  container.listen(commentReportsProvider, (_, _) {});
  await flush();
  return container;
}

Future<void> screen(WidgetTester tester, Reports repository) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        adminAccessSessionProvider.overrideWithValue((
          'account-a',
          'identity-a',
        )),
        commentReportsRepositoryProvider.overrideWithValue(repository),
      ],
      child: const MaterialApp(home: CommentReportsScreen()),
    ),
  );
  await tester.pump();
}

void main() {
  test('an earlier refresh cannot clear pending moderation feedback', () async {
    final repo = Reports();
    final container = await loaded(repo);
    final read = Completer<AdminReportPage>();
    final write = Completer<ReportActionResult>();
    repo.onRead = (_, _) => read.future;
    repo.onWrite = (_, _) => write.future;
    final ctrl = container.read(commentReportsProvider.notifier);
    final refresh = ctrl.refresh();
    final action = ctrl.act('comment-a', ReportAction.hide);
    read.complete(page());
    await refresh;
    expect(container.read(commentReportsProvider).busy, {'comment-a'});
    write.complete(
      const ReportActionResult(
        commentId: 'comment-a',
        moderationState: 'MODERATED',
        pendingCount: 0,
      ),
    );
    await action;
    expect(container.read(commentReportsProvider).busy, isEmpty);
    expect(container.read(commentReportsProvider).items, isEmpty);
  });
  testWidgets('closing Reports during a mutation is safe', (tester) async {
    final repo = Reports();
    final delayed = Completer<ReportActionResult>();
    repo.onWrite = (_, _) => delayed.future;
    await screen(tester, repo);
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CommentReportsScreen)),
    );
    final pending = container
        .read(commentReportsProvider.notifier)
        .act('comment-a', ReportAction.hide);
    await tester.pumpWidget(const SizedBox());
    delayed.complete(
      const ReportActionResult(
        commentId: 'comment-a',
        moderationState: 'MODERATED',
        pendingCount: 0,
      ),
    );
    await pending;
    expect(tester.takeException(), isNull);
  });
  test(
    'initial load is lazy; pagination deduplicates and preserves loaded context',
    () async {
      final repo = Reports()..onRead = (_, _) async => page(cursor: 'next');
      final container = await loaded(repo);
      expect(repo.reads, 1);
      final delayed = Completer<AdminReportPage>();
      repo.onRead = (_, _) => delayed.future;
      final ctrl = container.read(commentReportsProvider.notifier);
      final first = ctrl.loadMore(), duplicate = ctrl.loadMore();
      expect(repo.reads, 2);
      expect(container.read(commentReportsProvider).items.length, 1);
      delayed.complete(page(items: [report(), report('comment-b')]));
      await Future.wait([first, duplicate]);
      expect(
        container
            .read(commentReportsProvider)
            .items
            .map((item) => item.commentId),
        ['comment-a', 'comment-b'],
      );
      expect(container.read(commentReportsProvider).nextCursor, isNull);
    },
  );
  for (final action in [ReportAction.dismiss, ReportAction.hide]) {
    test(
      '$action merges only after confirmation and duplicate actions share one write',
      () async {
        final repo = Reports();
        final container = await loaded(repo);
        final pending = Completer<ReportActionResult>();
        repo.onWrite = (_, _) => pending.future;
        final ctrl = container.read(commentReportsProvider.notifier);
        final first = ctrl.act('comment-a', action),
            second = ctrl.act('comment-a', action);
        expect(container.read(commentReportsProvider).items.length, 1);
        expect(repo.writes, 1);
        pending.complete(
          const ReportActionResult(
            commentId: 'comment-a',
            moderationState: 'MODERATED',
            pendingCount: 0,
          ),
        );
        await Future.wait([first, second]);
        expect(container.read(commentReportsProvider).items, isEmpty);
        expect(container.read(commentReportsProvider).pendingCount, 0);
        expect(repo.reads, 1);
      },
    );
  }
  test(
    'failed mutation and failed refresh retain visible report context',
    () async {
      final repo = Reports();
      final container = await loaded(repo);
      final ctrl = container.read(commentReportsProvider.notifier);
      repo.onWrite = (_, _) async => throw const AuthApiException(
        code: 'NETWORK_ERROR',
        message: 'Offline',
      );
      await ctrl.act('comment-a', ReportAction.dismiss);
      expect(container.read(commentReportsProvider).items.length, 1);
      expect(container.read(commentReportsProvider).error, isNotNull);
      repo.onRead = (_, _) async => throw Exception('Fixture network failure');
      await ctrl.refresh();
      expect(container.read(commentReportsProvider).items.length, 1);
      expect(container.read(commentReportsProvider).loaded, true);
    },
  );
  test(
    'refresh retains content, deduplicates, and cannot resurrect a confirmed dismissal',
    () async {
      final repo = Reports();
      final container = await loaded(repo);
      final delayed = Completer<AdminReportPage>();
      repo.onRead = (_, _) => delayed.future;
      final ctrl = container.read(commentReportsProvider.notifier);
      final first = ctrl.refresh(), second = ctrl.refresh();
      expect(repo.reads, 2);
      expect(container.read(commentReportsProvider).items.length, 1);
      await ctrl.act('comment-a', ReportAction.dismiss);
      delayed.complete(page());
      await Future.wait([first, second]);
      expect(container.read(commentReportsProvider).items, isEmpty);
    },
  );
  test(
    'latest filter wins over an older page and restore updates only one reviewed card',
    () async {
      final repo = Reports();
      final container = await loaded(repo);
      final old = Completer<AdminReportPage>();
      repo.onRead = (filter, _) => filter == ReportFilter.pending
          ? old.future
          : Future.value(page(items: [report('comment-a', 'MODERATED')]));
      final ctrl = container.read(commentReportsProvider.notifier);
      final request = ctrl.refresh();
      await ctrl.refresh(ReportFilter.reviewed);
      old.complete(page(items: [report('old')]));
      await request;
      expect(
        container.read(commentReportsProvider).filter,
        ReportFilter.reviewed,
      );
      expect(
        container.read(commentReportsProvider).items.single.commentId,
        'comment-a',
      );
      await ctrl.act('comment-a', ReportAction.restore);
      expect(
        container.read(commentReportsProvider).items.single.moderationState,
        'VISIBLE',
      );
      expect(repo.reads, 3);
    },
  );
  test(
    '403 clears previously loaded metadata and actions; account switch clears pending data',
    () async {
      final repo = Reports();
      final container = await loaded(repo);
      repo.onRead = (_, _) async => throw const AuthApiException(
        code: 'FORBIDDEN',
        message: 'Forbidden',
        statusCode: 403,
      );
      await container.read(commentReportsProvider.notifier).refresh();
      expect(container.read(commentReportsProvider).forbidden, true);
      expect(container.read(commentReportsProvider).items, isEmpty);
      await container
          .read(commentReportsProvider.notifier)
          .act('comment-a', ReportAction.hide);
      expect(repo.writes, 0);
      container.updateOverrides([
        adminAccessSessionProvider.overrideWithValue(null),
        commentReportsRepositoryProvider.overrideWithValue(repo),
      ]);
      expect(container.read(commentReportsProvider).pendingCount, isNull);
      expect(container.read(commentReportsProvider).forbidden, true);
    },
  );
  test(
    'late moderation response cannot publish after account/session change',
    () async {
      final repo = Reports();
      final container = await loaded(repo);
      final delayed = Completer<ReportActionResult>();
      repo.onWrite = (_, _) => delayed.future;
      final action = container
          .read(commentReportsProvider.notifier)
          .act('comment-a', ReportAction.hide);
      container.updateOverrides([
        adminAccessSessionProvider.overrideWithValue(null),
        commentReportsRepositoryProvider.overrideWithValue(repo),
      ]);
      expect(container.read(commentReportsProvider).forbidden, true);
      delayed.complete(
        const ReportActionResult(
          commentId: 'comment-a',
          moderationState: 'MODERATED',
          pendingCount: 0,
        ),
      );
      await action;
      expect(container.read(commentReportsProvider).pendingCount, isNull);
    },
  );
  testWidgets(
    'pending card expands context; confirmed Dismiss updates count without refetch',
    (tester) async {
      final repo = Reports();
      await screen(tester, repo);
      await tester.pumpAndSettle();
      expect(find.text('Pending reports: 3'), findsOneWidget);
      await tester.tap(find.text('Demo movie comment-a'));
      await tester.pumpAndSettle();
      expect(find.text('Reported comment text'), findsOneWidget);
      expect(find.text('Parent context'), findsOneWidget);
      expect(find.text('Spam, Harassment'), findsOneWidget);
      await tester.ensureVisible(find.text('Dismiss reports'));
      await tester.tap(find.text('Dismiss reports'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(find.text('No pending reports.'), findsOneWidget);
      expect(find.text('Pending reports: 0'), findsOneWidget);
      expect(repo.reads, 1);
      expect(repo.writes, 1);
    },
  );
  testWidgets(
    'Hide and reviewed Restore preserve the existing screen and context',
    (tester) async {
      final repo = Reports();
      await screen(tester, repo);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Demo movie comment-a'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Hide comment'));
      await tester.tap(find.text('Hide comment'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(find.text('No pending reports.'), findsOneWidget);
      repo.onRead = (_, _) async =>
          page(items: [report('hidden', 'MODERATED')], count: 0);
      await tester.tap(find.text('Reviewed'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Demo movie hidden'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Restore comment'));
      await tester.tap(find.text('Restore comment'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(find.textContaining('visible'), findsOneWidget);
      expect(repo.reads, 2);
      expect(repo.writes, 2);
    },
  );
  testWidgets(
    'loading, empty, error and Retry are truthful, forbidden exposes no actions',
    (tester) async {
      final repo = Reports();
      final delayed = Completer<AdminReportPage>();
      repo.onRead = (_, _) => delayed.future;
      await screen(tester, repo);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      delayed.completeError(Exception('Fixture network'));
      await tester.pumpAndSettle();
      expect(find.text('No pending reports.'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
      repo.onRead = (_, _) async => page(items: [], count: 0);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('No pending reports.'), findsOneWidget);
      repo.onRead = (_, _) async => throw const AuthApiException(
        code: 'FORBIDDEN',
        message: 'Forbidden',
        statusCode: 403,
      );
      await tester.tap(find.byTooltip('Refresh reports'));
      await tester.pumpAndSettle();
      expect(find.text('You do not have access to reports.'), findsOneWidget);
      expect(find.text('Dismiss reports'), findsNothing);
    },
  );
  testWidgets('load more retains first card and renders each comment once', (
    tester,
  ) async {
    final repo = Reports()
      ..onRead = (_, cursor) async => cursor == null
          ? page(cursor: 'next')
          : page(items: [report(), report('b')]);
    await screen(tester, repo);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('report-comment-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('report-b')), findsOneWidget);
  });
  testWidgets(
    'Admin to Reports and Back never refetch the dashboard; only super admin gets entry',
    (tester) async {
      final admin = _Admin(), reports = Reports();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminRepositoryProvider.overrideWithValue(admin),
            commentReportsRepositoryProvider.overrideWithValue(reports),
            adminAccessSessionProvider.overrideWithValue((
              'account-a',
              'identity-a',
            )),
          ],
          child: const MaterialApp(home: AdminDashboardScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(reports.reads, 0);
      await tester.tap(find.byKey(const ValueKey('admin-reports-entry')));
      await tester.pumpAndSettle();
      expect(find.byType(CommentReportsScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(admin.reads, 1);
      await tester.pumpWidget(const SizedBox());
      admin.role = AdminRole.contentAdmin;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [adminRepositoryProvider.overrideWithValue(admin)],
          child: const MaterialApp(home: AdminDashboardScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('admin-reports-entry')), findsNothing);
    },
  );
  test(
    'HTTP repository sends bounded parameters, current token and one 401 retry only',
    () async {
      final firebase = _Firebase();
      var calls = 0;
      final api = AuthApiClient(
        client: MockClient((request) async {
          calls++;
          expect(request.url.path, '/api/v1/admin/comment-reports');
          expect(request.url.queryParameters, {
            'state': 'PENDING',
            'limit': '20',
          });
          if (calls == 1) {
            return http.Response(
              jsonEncode({'code': 'UNAUTHORIZED', 'message': 'Unauthorized'}),
              401,
            );
          }
          return http.Response(
            jsonEncode({
              'items': [],
              'nextCursor': null,
              'pendingCount': 0,
              'pendingCountCapped': false,
            }),
            200,
          );
        }),
      );
      final result = await HttpCommentReportsRepository(
        api,
        firebase,
      ).list(ReportFilter.pending);
      expect(result.items, isEmpty);
      expect(firebase.refresh, [false, true]);
      expect(calls, 2);
      api.client.close();
    },
  );
}

class _Admin extends Fake implements AdminRepository {
  int reads = 0;
  AdminRole role = AdminRole.superAdmin;
  @override
  Future<AdminDashboard> dashboard() async {
    reads++;
    return AdminDashboard(
      role: role,
      counts: const AdminCounts(
        total: 0,
        drafts: 0,
        inReview: 0,
        published: 0,
        expiringRights: 0,
      ),
    );
  }

  @override
  Future<List<AdminCatalogueItem>> catalogue({
    String? query,
    String? state,
  }) async => [];
}

class _Firebase extends Fake implements FirebaseAuthGateway {
  final refresh = <bool>[];
  @override
  Future<String> getIdToken({bool forceRefresh = false}) async {
    refresh.add(forceRefresh);
    return 'fixture-token';
  }
}
