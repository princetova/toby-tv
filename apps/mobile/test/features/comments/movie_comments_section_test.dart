import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/catalogue/presentation/movie_details_screen.dart';
import 'package:toby_tv/features/comments/application/comment_controller.dart';
import 'package:toby_tv/features/comments/domain/comment_models.dart';
import 'package:toby_tv/features/comments/presentation/movie_comments_section.dart';
import 'package:toby_tv/features/profile/application/public_profile_controller.dart';
import 'package:toby_tv/features/profile/data/public_profile_repository.dart';
import 'package:toby_tv/features/profile/domain/public_profile.dart';

import '../catalogue/catalogue_test_repository.dart';
import 'comment_test_repository.dart';

const titleId = 'movie-1';

void main() {
  testWidgets('comments expose loading then truthful empty state', (
    tester,
  ) async {
    final gate = Completer<CommentPage>();
    final repository = FakeCommentRepository(onComments: (_, _) => gate.future);

    await _pumpSection(tester, repository);
    expect(find.byKey(const ValueKey('comments-loading')), findsOneWidget);

    gate.complete(const CommentPage(items: [], totalCount: 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('comments-empty')), findsOneWidget);
    expect(find.text('Comments (0)'), findsOneWidget);
  });

  testWidgets('initial error is distinct and Retry recovers', (tester) async {
    var calls = 0;
    final repository = FakeCommentRepository(
      onComments: (_, _) async {
        calls++;
        if (calls == 1) throw StateError('offline');
        return const CommentPage(items: [], totalCount: 0);
      },
    );

    await _pumpSection(tester, repository);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('comments-error')), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('comments-empty')), findsOneWidget);
    expect(calls, 2);
  });

  testWidgets('confirmed post appears and sort changes without detail reload', (
    tester,
  ) async {
    final existing = comment('existing');
    final repository =
        FakeCommentRepository(
            onComments: (sort, _) async =>
                CommentPage(items: [existing], totalCount: 1),
          )
          ..onCreate = (_, body) async => comment(
            'created',
            body: body,
            ownedByViewer: true,
            createdAt: DateTime.utc(2026, 9, 1, 13),
          );

    await _pumpSection(tester, repository);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('comment-composer')),
      'A confirmed comment',
    );
    await tester.tap(find.byKey(const ValueKey('post-comment')));
    await tester.pumpAndSettle();

    expect(find.text('A confirmed comment'), findsOneWidget);
    expect(find.text('Comments (2)'), findsOneWidget);
    await tester.tap(find.text('Top'));
    await tester.pumpAndSettle();
    expect(repository.commentCalls.last.$1, CommentSort.top);
  });

  testWidgets(
    'reply closes its composer and appears once without a lifecycle exception',
    (tester) async {
      final root = comment('root', body: 'Root comment');
      final repository =
          FakeCommentRepository(
              onComments: (_, _) async =>
                  CommentPage(items: [root], totalCount: 1),
            )
            ..onReply = (_, body) async => comment(
              'confirmed-reply',
              parentCommentId: root.id,
              body: body,
            );

      await _pumpSection(tester, repository);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('comment-reply-root')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('comment-body-dialog')), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('comment-body-field')),
        'A safe reply',
      );
      await tester.tap(find.byKey(const ValueKey('comment-body-save')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('comment-body-dialog')), findsNothing);
      expect(find.text('A safe reply'), findsOneWidget);
      expect(repository.replyMutationCalls, [(root.id, 'A safe reply')]);
      expect(repository.commentCalls, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('comment avatar opens profile and Back preserves comment state', (
    tester,
  ) async {
    final root = comment(
      'root',
      body: 'Open my profile',
      publicProfileId: 'public-a',
      authorName: 'Viewer A',
    );
    final comments = FakeCommentRepository(
      onComments: (_, _) async => CommentPage(items: [root], totalCount: 1),
    );
    final profiles = _FakePublicProfileRepository();
    await _pumpSection(tester, comments, publicProfiles: profiles);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('comment-author-avatar-root')));
    await tester.pumpAndSettle();
    expect(find.text('Viewer Profile'), findsOneWidget);
    expect(profiles.calls, ['public-a']);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Open my profile'), findsOneWidget);
    expect(comments.commentCalls, hasLength(1));
  });

  testWidgets('comment name and reply author both open the correct profile', (
    tester,
  ) async {
    final root = comment('root', replyCount: 1, publicProfileId: 'public-a');
    final reply = comment(
      'reply',
      parentCommentId: root.id,
      publicProfileId: 'public-b',
      authorName: 'Viewer B',
    );
    final comments = FakeCommentRepository(
      onComments: (_, _) async => CommentPage(items: [root], totalCount: 1),
      onReplies: (_, _) async => CommentPage(items: [reply]),
    );
    final profiles = _FakePublicProfileRepository();
    await _pumpSection(tester, comments, publicProfiles: profiles);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('comment-author-name-root')));
    await tester.pumpAndSettle();
    expect(profiles.calls, ['public-a']);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('comment-replies-root')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('comment-author-name-reply')));
    await tester.pumpAndSettle();
    expect(profiles.calls, ['public-a', 'public-b']);
  });

  testWidgets('Like responds optimistically and rapid taps mutate once', (
    tester,
  ) async {
    final root = comment('root', body: 'Root comment');
    final gate = Completer<MovieComment>();
    final repository = FakeCommentRepository(
      onComments: (_, _) async => CommentPage(items: [root], totalCount: 1),
    )..onSetLiked = (_, _) => gate.future;

    await _pumpSection(tester, repository);
    await tester.pumpAndSettle();
    final like = find.byKey(const ValueKey('comment-like-root'));
    await tester.tap(like);
    await tester.tap(like);
    await tester.pump();

    expect(find.byIcon(Icons.thumb_up_rounded), findsOneWidget);
    expect(find.descendant(of: like, matching: find.text('1')), findsOneWidget);
    expect(tester.widget<TextButton>(like).onPressed, isNull);
    expect(repository.likeCalls, [(root.id, true)]);

    gate.complete(root.copyWith(likedByViewer: true, likeCount: 1));
    await tester.pumpAndSettle();
    expect(tester.widget<TextButton>(like).onPressed, isNotNull);
    expect(repository.commentCalls, hasLength(1));
  });

  testWidgets(
    'Movie Details remains usable while comments load independently',
    (tester) async {
      final commentGate = Completer<CommentPage>();
      final comments = FakeCommentRepository(
        onComments: (_, _) => commentGate.future,
      );
      final catalogue = FakeCatalogueRepository(items: const [lumenDrift]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            catalogueRepositoryProvider.overrideWithValue(catalogue),
            commentRepositoryProvider.overrideWithValue(comments),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const Scaffold(body: MovieDetailsScreen(slug: 'lumen-drift')),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Lumen Drift'), findsOneWidget);
      expect(find.text('104 min'), findsOneWidget);
      expect(find.byKey(const ValueKey('movie-details-play')), findsOneWidget);
      expect(find.byKey(const ValueKey('comments-loading')), findsOneWidget);

      commentGate.complete(const CommentPage(items: [], totalCount: 0));
      await tester.pumpAndSettle();
    },
  );
}

Future<void> _pumpSection(
  WidgetTester tester,
  FakeCommentRepository repository, {
  PublicProfileRepository? publicProfiles,
}) => tester.pumpWidget(
  ProviderScope(
    overrides: [
      commentRepositoryProvider.overrideWithValue(repository),
      if (publicProfiles != null)
        publicProfileRepositoryProvider.overrideWithValue(publicProfiles),
    ],
    child: MaterialApp(
      theme: AppTheme.dark,
      home: const Scaffold(
        body: SingleChildScrollView(
          child: MovieCommentsSection(titleId: titleId),
        ),
      ),
    ),
  ),
);

class _FakePublicProfileRepository implements PublicProfileRepository {
  final calls = <String>[];

  @override
  Future<PublicProfile> get(String publicProfileId) async {
    calls.add(publicProfileId);
    return PublicProfile(
      publicProfileId: publicProfileId,
      displayName: publicProfileId == 'public-b' ? 'Viewer B' : 'Viewer A',
      isViewer: false,
    );
  }
}
