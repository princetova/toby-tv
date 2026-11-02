import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/chat_requests/application/chat_request_controller.dart';
import '../chat_requests/chat_request_test_repository.dart';
import 'package:toby_tv/features/catalogue/presentation/movie_details_screen.dart';
import 'package:toby_tv/features/comments/application/comment_controller.dart';
import 'package:toby_tv/features/comments/domain/comment_models.dart';
import 'package:toby_tv/features/comments/presentation/movie_comments_section.dart';
import 'package:toby_tv/features/profile/application/public_profile_controller.dart';
import 'package:toby_tv/features/profile/data/public_profile_repository.dart';
import 'package:toby_tv/features/profile/domain/public_profile.dart';
import 'package:toby_tv/features/social_media/application/social_media_picker_controller.dart';
import 'package:toby_tv/features/social_media/data/social_media_repository.dart';
import 'package:toby_tv/features/social_media/domain/social_media_asset.dart';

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

  testWidgets('comments remain usable at 320px and 200 percent text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final repository = FakeCommentRepository(
      onComments: (_, _) async => CommentPage(
        items: [
          comment(
            'narrow',
            authorName: 'A deliberately long viewer name',
            body:
                'A long respectful comment that must wrap instead of overflowing the compact details layout.',
          ),
        ],
        totalCount: 1,
      ),
    );

    await _pumpSection(
      tester,
      repository,
      textScaler: const TextScaler.linear(2),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byKey(const ValueKey('comment-composer')), findsOneWidget);
    expect(find.textContaining('long respectful comment'), findsOneWidget);
    expect(tester.takeException(), isNull);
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

  testWidgets('comment composer keeps its leading icon centered', (
    tester,
  ) async {
    await _pumpSection(tester, FakeCommentRepository());
    await tester.pumpAndSettle();

    final composer = tester.widget<TextField>(
      find.byKey(const ValueKey('comment-composer')),
    );
    final decoration = composer.decoration!;
    final icon = decoration.prefixIcon! as Align;

    expect(icon.alignment, Alignment.center);
    expect(decoration.prefixIconConstraints?.minWidth, 48);
    expect(decoration.prefixIconConstraints?.minHeight, 48);
    expect(composer.minLines, 2);
    expect(composer.maxLines, 5);
    expect(composer.textAlignVertical, TextAlignVertical.top);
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

  testWidgets('shared picker supports GIF-only post and removable preview', (
    tester,
  ) async {
    final selected = _gif('selected');
    final repository = FakeCommentRepository()
      ..onCreateMedia = (_, body, media) async => comment(
        'media-comment',
        body: body,
        media: media,
        ownedByViewer: true,
      );
    final social = _FakeSocialMediaRepository(gifs: [selected]);
    await _pumpSection(tester, repository, socialMedia: social);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('comment-add-media')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('social-media-selected')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('comment-selected-media')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('remove-comment-media')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('comment-selected-media')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('comment-add-media')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('social-media-selected')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('post-comment')));
    await tester.pumpAndSettle();

    expect(repository.createCalls, [(titleId, '')]);
    expect(repository.createMediaCalls.single?.mediaId, 'selected');
    expect(
      find.byKey(const ValueKey('comment-media-selected')),
      findsOneWidget,
    );
  });

  testWidgets('failed media post preserves the selected draft for retry', (
    tester,
  ) async {
    final repository = FakeCommentRepository()
      ..onCreateMedia = (_, _, _) => Future.error(StateError('rejected'));
    await _pumpSection(
      tester,
      repository,
      socialMedia: _FakeSocialMediaRepository(gifs: [_gif('retry')]),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('comment-add-media')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('social-media-retry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('post-comment')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('comment-selected-media')),
      findsOneWidget,
    );
    expect(repository.createCalls, hasLength(1));
  });

  testWidgets('account/profile switch clears an unsubmitted media draft', (
    tester,
  ) async {
    final comments = FakeCommentRepository();
    final social = _FakeSocialMediaRepository(gifs: [_gif('private-draft')]);
    final container = ProviderContainer(
      overrides: [
        commentRepositoryProvider.overrideWithValue(comments),
        socialMediaRepositoryProvider.overrideWithValue(social),
        chatRequestsOwnerProvider.overrideWithValue('fixture-owner'),
        chatRequestRepositoryProvider.overrideWithValue(FakeChatRequests()),
        commentDraftOwnerProvider.overrideWith(
          (ref) => ref.watch(_testOwnerProvider),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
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
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('comment-add-media')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('social-media-private-draft')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('comment-selected-media')),
      findsOneWidget,
    );

    container.read(_testOwnerProvider.notifier).update('owner-b');
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('comment-selected-media')), findsNothing);
    expect(comments.commentCalls, hasLength(2));
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('comment-composer')))
          .controller
          ?.text,
      isEmpty,
    );
  });

  testWidgets(
    'reply composer posts sticker media and closes without lifecycle errors',
    (tester) async {
      final root = comment('root', body: 'Root comment');
      final selected = _sticker('peak');
      final repository =
          FakeCommentRepository(
              onComments: (_, _) async =>
                  CommentPage(items: [root], totalCount: 1),
            )
            ..onReplyMedia = (_, body, media) async => comment(
              'sticker-reply',
              parentCommentId: root.id,
              body: body,
              media: media,
            );
      await _pumpSection(
        tester,
        repository,
        socialMedia: _FakeSocialMediaRepository(stickerItems: [selected]),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('comment-reply-root')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('reply-add-media')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stickers'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('social-media-peak')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('comment-body-save')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('comment-body-dialog')), findsNothing);
      expect(repository.replyMutationCalls, [(root.id, '')]);
      expect(repository.replyMediaCalls.single?.mediaId, 'peak');
      expect(find.byKey(const ValueKey('comment-media-peak')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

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
    'liking one root rebuilds only that row and preserves composer chrome',
    (tester) async {
      final first = comment('first', body: 'First comment');
      final second = comment('second', body: 'Second comment');
      final gate = Completer<MovieComment>();
      final repository = FakeCommentRepository(
        onComments: (_, _) async =>
            CommentPage(items: [first, second], totalCount: 2),
      )..onSetLiked = (_, _) => gate.future;

      await _pumpSection(tester, repository);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('comment-composer')),
        'Draft stays here',
      );
      final composerBefore = tester.widget<TextField>(
        find.byKey(const ValueKey('comment-composer')),
      );
      final firstBefore = tester.widget(
        find.byKey(const ValueKey('comment-first')),
      );
      final secondBefore = tester.widget(
        find.byKey(const ValueKey('comment-second')),
      );

      await tester.tap(find.byKey(const ValueKey('comment-like-first')));
      await tester.pump();

      expect(
        identical(
          tester.widget(find.byKey(const ValueKey('comment-first'))),
          firstBefore,
        ),
        isFalse,
      );
      expect(
        identical(
          tester.widget(find.byKey(const ValueKey('comment-second'))),
          secondBefore,
        ),
        isTrue,
      );
      expect(
        identical(
          tester.widget<TextField>(
            find.byKey(const ValueKey('comment-composer')),
          ),
          composerBefore,
        ),
        isTrue,
      );
      expect(composerBefore.controller!.text, 'Draft stays here');

      gate.complete(first.copyWith(likedByViewer: true, likeCount: 1));
      await tester.pumpAndSettle();
      expect(
        identical(
          tester.widget(find.byKey(const ValueKey('comment-second'))),
          secondBefore,
        ),
        isTrue,
      );
    },
  );

  testWidgets('one reply thread update leaves another expanded thread stable', (
    tester,
  ) async {
    final firstRoot = comment('first-root', replyCount: 1);
    final secondRoot = comment('second-root', replyCount: 1);
    final firstReply = comment(
      'first-reply',
      parentCommentId: firstRoot.id,
      body: 'First reply',
    );
    final secondReply = comment(
      'second-reply',
      parentCommentId: secondRoot.id,
      body: 'Second reply',
    );
    final gate = Completer<MovieComment>();
    final repository = FakeCommentRepository(
      onComments: (_, _) async =>
          CommentPage(items: [firstRoot, secondRoot], totalCount: 2),
      onReplies: (rootId, _) async => CommentPage(
        items: [rootId == firstRoot.id ? firstReply : secondReply],
      ),
    )..onSetLiked = (_, _) => gate.future;

    await _pumpSection(tester, repository);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('comment-replies-first-root')));
    await tester.pumpAndSettle();
    final secondReplies = find.byKey(
      const ValueKey('comment-replies-second-root'),
    );
    await tester.ensureVisible(secondReplies);
    await tester.pumpAndSettle();
    await tester.tap(secondReplies);
    await tester.pumpAndSettle();

    final secondRootBefore = tester.widget(
      find.byKey(const ValueKey('comment-second-root')),
    );
    final secondReplyBefore = tester.widget(
      find.byKey(const ValueKey('comment-second-reply')),
    );
    final firstReplyLike = find.byKey(
      const ValueKey('comment-like-first-reply'),
    );
    await tester.ensureVisible(firstReplyLike);
    await tester.pumpAndSettle();
    await tester.tap(firstReplyLike);
    await tester.pump();

    expect(
      identical(
        tester.widget(find.byKey(const ValueKey('comment-second-root'))),
        secondRootBefore,
      ),
      isTrue,
    );
    expect(
      identical(
        tester.widget(find.byKey(const ValueKey('comment-second-reply'))),
        secondReplyBefore,
      ),
      isTrue,
    );

    gate.complete(firstReply.copyWith(likedByViewer: true, likeCount: 1));
    await tester.pumpAndSettle();
    expect(find.text('Second reply'), findsOneWidget);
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
  SocialMediaRepository? socialMedia,
  TextScaler textScaler = TextScaler.noScaling,
}) => tester.pumpWidget(
  ProviderScope(
    overrides: [
      commentRepositoryProvider.overrideWithValue(repository),
      chatRequestsOwnerProvider.overrideWithValue('fixture-owner'),
      chatRequestRepositoryProvider.overrideWithValue(FakeChatRequests()),
      if (publicProfiles != null)
        publicProfileRepositoryProvider.overrideWithValue(publicProfiles),
      if (socialMedia != null)
        socialMediaRepositoryProvider.overrideWithValue(socialMedia),
    ],
    child: MaterialApp(
      theme: AppTheme.dark,
      home: MediaQuery(
        data: MediaQueryData(textScaler: textScaler),
        child: const Scaffold(
          body: SingleChildScrollView(
            child: MovieCommentsSection(titleId: titleId),
          ),
        ),
      ),
    ),
  ),
);

SocialMediaAsset _gif(String id) => SocialMediaAsset(
  type: SocialMediaAssetType.gif,
  source: SocialMediaSource.tenor,
  mediaId: id,
  previewRef: 'https://invalid.example.test/$id.gif',
  mediaRef: 'https://invalid.example.test/$id-full.gif',
  width: 320,
  height: 180,
);

SocialMediaAsset _sticker(String id) => SocialMediaAsset(
  type: SocialMediaAssetType.sticker,
  source: SocialMediaSource.tobyTv,
  mediaId: id,
  previewRef: 'https://invalid.example.test/$id.webp',
  mediaRef: 'https://invalid.example.test/$id.webp',
  width: 512,
  height: 512,
);

class _FakeSocialMediaRepository implements SocialMediaRepository {
  _FakeSocialMediaRepository({
    this.gifs = const [],
    this.stickerItems = const [],
  });

  final List<SocialMediaAsset> gifs;
  final List<SocialMediaAsset> stickerItems;

  @override
  Future<SocialMediaPage<SocialMediaAsset>> trendingGifs({
    String? cursor,
  }) async => SocialMediaPage(items: gifs);

  @override
  Future<SocialMediaPage<SocialMediaAsset>> searchGifs(
    String query, {
    String? cursor,
  }) async => SocialMediaPage(items: gifs);

  @override
  Future<SocialMediaPage<StickerPack>> stickerPacks({String? cursor}) async =>
      SocialMediaPage(
        items: stickerItems.isEmpty
            ? const []
            : const [
                StickerPack(
                  id: 'movie-night',
                  name: 'Movie Night',
                  stickerCount: 1,
                ),
              ],
      );

  @override
  Future<SocialMediaPage<SocialMediaAsset>> stickers(
    String packId, {
    String? cursor,
  }) async => SocialMediaPage(items: stickerItems);
}

final _testOwnerProvider = NotifierProvider<_TestOwner, String?>(
  _TestOwner.new,
);

class _TestOwner extends Notifier<String?> {
  @override
  String? build() => 'owner-a';

  void update(String value) => state = value;
}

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
