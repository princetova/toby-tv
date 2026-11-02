import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/admin/application/admin_users_controller.dart';
import 'package:toby_tv/features/admin/data/admin_users_repository.dart';
import 'package:toby_tv/features/admin/domain/admin_users_models.dart';
import 'package:toby_tv/features/admin/presentation/admin_users_screen.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';

void main() {
  testWidgets('renders privacy-safe audience totals and profile rows', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, _FakeAdminUsersRepository());

    expect(find.text('Users & audience'), findsOneWidget);
    expect(find.text('Registered accounts'), findsOneWidget);
    expect(find.text('Viewing profiles'), findsWidgets);
    expect(find.text('Ada'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.textContaining('Joined Oct 20, 2026'), findsNWidgets(2));
    expect(find.textContaining('@'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label == 'Registered accounts: 3',
      ),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('debounces profile-name search and replaces the page', (
    tester,
  ) async {
    final repository = _FakeAdminUsersRepository();
    await _pump(tester, repository);

    await tester.enterText(
      find.byKey(const ValueKey('admin-users-search')),
      'Nia',
    );
    await tester.pump(const Duration(milliseconds: 349));
    expect(repository.queries, [null]);
    await tester.pump(const Duration(milliseconds: 2));
    await tester.pumpAndSettle();

    expect(repository.queries, [null, 'Nia']);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('admin-user-profile-profile-nia')),
        matching: find.text('Nia'),
      ),
      findsOneWidget,
    );
    expect(find.text('Ada'), findsNothing);
  });

  testWidgets('shows an empty search result without losing summary totals', (
    tester,
  ) async {
    final repository = _FakeAdminUsersRepository(profiles: const []);
    await _pump(tester, repository);

    expect(
      find.text('No viewing profiles have been created yet.'),
      findsOneWidget,
    );
    expect(find.text('Registered accounts'), findsOneWidget);
  });

  testWidgets('initial failure has a safe retry path', (tester) async {
    final repository = _FakeAdminUsersRepository()..failSummaryOnce = true;
    await _pump(tester, repository);

    expect(
      find.text('Audience information is unavailable right now.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Ada'), findsOneWidget);
    expect(repository.summaryCalls, 2);
  });

  testWidgets('forbidden response explains authorization safely', (
    tester,
  ) async {
    await _pump(
      tester,
      _FakeAdminUsersRepository(
        summaryError: const AuthApiException(
          code: 'FORBIDDEN',
          message: 'server detail must not leak',
          statusCode: 403,
        ),
      ),
    );

    expect(
      find.text('You do not have permission to view audience information.'),
      findsOneWidget,
    );
    expect(find.textContaining('server detail'), findsNothing);
  });

  testWidgets('loads the next cursor page lazily and retries a page failure', (
    tester,
  ) async {
    final firstPage = List.generate(
      24,
      (index) => _profile('first-$index', 'Profile $index', index + 1),
    );
    final repository = _FakeAdminUsersRepository(profiles: firstPage)
      ..nextCursor = 'page-two'
      ..nextProfiles = [_profile('next-profile', 'Next Profile', 25)]
      ..failPaginationOnce = true;
    await _pump(tester, repository);

    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(0, -5000),
      5000,
    );
    await tester.pumpAndSettle();
    expect(find.text('Could not load more. Retry'), findsOneWidget);

    await tester.tap(find.text('Could not load more. Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Next Profile'), findsOneWidget);
    expect(repository.cursors, [null, 'page-two', 'page-two']);
  });

  testWidgets('a new search supersedes a pending pagination request', (
    tester,
  ) async {
    final pendingPage = Completer<AdminUsersPage>();
    final repository =
        _FakeAdminUsersRepository(
            profiles: List.generate(
              24,
              (index) =>
                  _profile('profile-$index', 'Profile $index', index + 1),
            ),
          )
          ..nextCursor = 'page-two'
          ..paginationCompleter = pendingPage;
    await _pump(tester, repository);

    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(0, -5000),
      5000,
    );
    await tester.pump();
    expect(repository.cursors, [null, 'page-two']);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.drag(
      find.byType(CustomScrollView),
      const Offset(0, 5000),
    );
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('admin-users-search')),
      'Profile 1',
    );
    await tester.pump(const Duration(milliseconds: 351));
    await tester.pump();

    expect(repository.queries, [null, null, 'Profile 1']);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    pendingPage.complete(const AdminUsersPage(items: [], nextCursor: null));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('remains usable on a narrow screen at 200 percent text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _pump(tester, _FakeAdminUsersRepository(), textScale: 2);

    expect(find.text('Users & audience'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pump(
  WidgetTester tester,
  AdminUsersRepository repository, {
  double textScale = 1,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [adminUsersRepositoryProvider.overrideWithValue(repository)],
      child: MaterialApp(
        theme: AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const AdminUsersScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

AdminUserProfile _profile(String id, String name, int day) => AdminUserProfile(
  id: id,
  profileName: name,
  createdAt: DateTime.utc(2026, 10, day.clamp(1, 28)),
  status: 'ACTIVE',
);

class _FakeAdminUsersRepository implements AdminUsersRepository {
  _FakeAdminUsersRepository({
    List<AdminUserProfile>? profiles,
    this.summaryError,
  }) : profiles =
           profiles ??
           [
             AdminUserProfile(
               id: 'profile-ada',
               profileName: 'Ada',
               createdAt: _joinedAt,
               status: 'ACTIVE',
             ),
             AdminUserProfile(
               id: 'profile-nia',
               profileName: 'Nia',
               createdAt: _joinedAt,
               status: 'PENDING_VERIFICATION',
             ),
           ];

  static final _joinedAt = DateTime.utc(2026, 10, 20);
  final List<AdminUserProfile> profiles;
  final Object? summaryError;
  List<AdminUserProfile> nextProfiles = const [];
  String? nextCursor;
  bool failSummaryOnce = false;
  bool failPaginationOnce = false;
  Completer<AdminUsersPage>? paginationCompleter;
  int summaryCalls = 0;
  final queries = <String?>[];
  final cursors = <String?>[];

  @override
  Future<AdminUsersSummary> summary() async {
    summaryCalls++;
    if (summaryError case final error?) throw error;
    if (failSummaryOnce) {
      failSummaryOnce = false;
      throw StateError('offline');
    }
    return const AdminUsersSummary(registeredAccounts: 3, viewingProfiles: 2);
  }

  @override
  Future<AdminUsersPage> users({
    String? query,
    String? cursor,
    int limit = 20,
  }) async {
    queries.add(query?.isEmpty ?? true ? null : query);
    cursors.add(cursor);
    if (cursor != null) {
      if (paginationCompleter case final completer?) {
        return completer.future;
      }
      if (failPaginationOnce) {
        failPaginationOnce = false;
        throw StateError('page failed');
      }
      return AdminUsersPage(items: nextProfiles, nextCursor: null);
    }
    final normalized = query?.toLowerCase();
    final filtered = normalized == null || normalized.isEmpty
        ? profiles
        : profiles
              .where(
                (profile) =>
                    profile.profileName.toLowerCase().contains(normalized),
              )
              .toList();
    return AdminUsersPage(items: filtered, nextCursor: nextCursor);
  }
}
