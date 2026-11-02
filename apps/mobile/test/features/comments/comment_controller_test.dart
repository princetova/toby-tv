import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/comments/application/comment_controller.dart';
import 'package:toby_tv/features/comments/domain/comment_models.dart';
import 'package:toby_tv/features/social_media/domain/social_media_asset.dart';

import 'comment_test_repository.dart';

const titleId = 'movie-1';

CommentThreadKey _key([String ownerKey = 'account-a:profile-a']) =>
    CommentThreadKey(contentId: titleId, ownerKey: ownerKey);

void main() {
  test('initial comments load and empty responses complete normally', () async {
    final repository = FakeCommentRepository();
    final harness = await _harness(repository);

    expect(harness.value.items, isEmpty);
    expect(harness.value.totalCount, 0);
    expect(repository.commentCalls, [(CommentSort.newest, null)]);
  });

  test('initial failure exits loading with an error', () async {
    final repository = FakeCommentRepository(
      onComments: (_, _) => Future.error(StateError('offline')),
    );
    final container = _container(repository);
    final provider = movieCommentsProvider(_key());
    final subscription = container.listen(provider, (_, _) {});
    addTearDown(subscription.close);
    addTearDown(container.dispose);

    await expectLater(container.read(provider.future), throwsStateError);
    expect(container.read(provider).hasError, isTrue);
  });

  test(
    'profile switch reloads comments without retaining prior-owner state',
    () async {
      final accountA = comment('account-a', likedByViewer: true, likeCount: 1);
      final accountB = comment('account-b', likeCount: 4);
      final accountBGate = Completer<CommentPage>();
      var requestCount = 0;
      final repository = FakeCommentRepository(
        onComments: (_, _) {
          requestCount++;
          return requestCount == 1
              ? Future.value(CommentPage(items: [accountA], totalCount: 1))
              : accountBGate.future;
        },
      );
      final container = ProviderContainer(
        overrides: [commentRepositoryProvider.overrideWithValue(repository)],
      );
      final provider = movieCommentsProvider(_key());
      final subscription = container.listen(provider, (_, _) {});
      addTearDown(subscription.close);
      addTearDown(container.dispose);

      expect(
        (await container.read(provider.future)).items.single.id,
        'account-a',
      );
      final nextProvider = movieCommentsProvider(_key('account-b:profile-b'));
      final nextSubscription = container.listen(nextProvider, (_, _) {});
      addTearDown(nextSubscription.close);
      await Future<void>.delayed(Duration.zero);

      expect(requestCount, 2);
      expect(container.read(nextProvider).isLoading, isTrue);
      expect(container.read(nextProvider).value, isNull);

      accountBGate.complete(CommentPage(items: [accountB], totalCount: 1));
      expect(
        (await container.read(nextProvider.future)).items.single.id,
        'account-b',
      );
    },
  );

  test(
    'prior-owner like completion cannot overwrite the next profile',
    () async {
      final sharedForA = comment('shared');
      final sharedForB = comment('shared', likeCount: 8);
      final likeGate = Completer<MovieComment>();
      var requestCount = 0;
      final repository = FakeCommentRepository(
        onComments: (_, _) async {
          requestCount++;
          return CommentPage(
            items: [requestCount == 1 ? sharedForA : sharedForB],
            totalCount: 1,
          );
        },
      )..onSetLiked = (_, _) => likeGate.future;
      final container = ProviderContainer(
        overrides: [commentRepositoryProvider.overrideWithValue(repository)],
      );
      final provider = movieCommentsProvider(_key());
      final subscription = container.listen(provider, (_, _) {});
      addTearDown(subscription.close);
      addTearDown(container.dispose);
      await container.read(provider.future);

      final oldLike = container.read(provider.notifier).toggleLike(sharedForA);
      final nextProvider = movieCommentsProvider(_key('account-b:profile-b'));
      final nextSubscription = container.listen(nextProvider, (_, _) {});
      addTearDown(nextSubscription.close);
      final nextProfile = await container.read(nextProvider.future);
      expect(nextProfile.items.single.likeCount, 8);

      likeGate.complete(sharedForA.copyWith(likedByViewer: true, likeCount: 1));
      await oldLike;
      expect(
        container.read(nextProvider).requireValue.items.single.likeCount,
        8,
      );
    },
  );

  test(
    'pagination preserves items and deduplicates concurrent loads',
    () async {
      final gate = Completer<CommentPage>();
      final first = comment('one');
      final second = comment('two');
      final repository = FakeCommentRepository(
        onComments: (_, cursor) => cursor == null
            ? Future.value(
                CommentPage(items: [first], nextCursor: 'next', totalCount: 2),
              )
            : gate.future,
      );
      final harness = await _harness(repository);

      final firstLoad = harness.controller.loadMore();
      final duplicateLoad = harness.controller.loadMore();
      gate.complete(CommentPage(items: [first, second]));
      await Future.wait([firstLoad, duplicateLoad]);

      expect(harness.state.items.map((item) => item.id), ['one', 'two']);
      expect(repository.commentCalls, hasLength(2));
    },
  );

  test(
    'confirmed post inserts locally and failed post preserves state',
    () async {
      final existing = comment('existing');
      final created = comment('created', ownedByViewer: true);
      final repository = FakeCommentRepository(
        onComments: (_, _) async =>
            CommentPage(items: [existing], totalCount: 1),
      )..onCreate = (_, body) async => created.copyWith(body: body);
      final harness = await _harness(repository);

      await harness.controller.post('Confirmed');
      expect(harness.state.items.map((item) => item.id), [
        'created',
        'existing',
      ]);
      expect(harness.state.totalCount, 2);

      repository.onCreate = (_, _) => Future.error(StateError('rejected'));
      await expectLater(
        harness.controller.post('Not confirmed'),
        throwsStateError,
      );
      expect(harness.state.items.map((item) => item.id), [
        'created',
        'existing',
      ]);
      expect(harness.state.totalCount, 2);
    },
  );

  test(
    'media-only post forwards identity and inserts canonical response once',
    () async {
      final selected = _gif('selected');
      final canonical = _gif('canonical');
      final repository = FakeCommentRepository()
        ..onCreateMedia = (_, body, media) async {
          expect(body, isEmpty);
          expect(media, same(selected));
          return comment('media', body: '', media: canonical);
        };
      final harness = await _harness(repository);

      await harness.controller.post('', media: selected);

      expect(harness.state.items.single.media?.mediaId, 'canonical');
      expect(repository.createCalls, [(titleId, '')]);
      expect(repository.createMediaCalls, [selected]);
      expect(repository.commentCalls, hasLength(1));
    },
  );

  test('reply and like mutations merge only confirmed comment state', () async {
    final root = comment('root');
    final reply = comment('reply', parentCommentId: root.id);
    final repository = FakeCommentRepository(
      onComments: (_, _) async => CommentPage(items: [root], totalCount: 1),
      onReplies: (_, _) async => const CommentPage(items: []),
    );
    repository.onReply = (_, _) async => reply;
    repository.onSetLiked = (_, liked) async =>
        root.copyWith(likedByViewer: liked, likeCount: liked ? 1 : 0);
    final harness = await _harness(repository);

    await harness.controller.loadReplies(root.id);
    await harness.controller.reply(root, 'Reply');
    expect(harness.state.items.single.replyCount, 1);
    expect(harness.state.threads[root.id]!.items.single.id, 'reply');

    await harness.controller.toggleLike(harness.state.items.single);
    expect(harness.state.items.single.likedByViewer, isTrue);
    expect(harness.state.items.single.likeCount, 1);
    await harness.controller.toggleLike(harness.state.items.single);
    expect(harness.state.items.single.likedByViewer, isFalse);
    expect(repository.commentCalls, hasLength(1));
  });

  test(
    'confirmed reply creates a local thread once without refetching the feed',
    () async {
      final root = comment('root');
      final confirmedReply = comment(
        'reply',
        parentCommentId: root.id,
        body: 'Confirmed reply',
      );
      final gate = Completer<MovieComment>();
      final repository = FakeCommentRepository(
        onComments: (_, _) async => CommentPage(items: [root], totalCount: 1),
      )..onReply = (_, _) => gate.future;
      final harness = await _harness(repository);

      final first = harness.controller.reply(root, 'Confirmed reply');
      final duplicate = harness.controller.reply(root, 'Confirmed reply');
      expect(identical(first, duplicate), isTrue);
      expect(repository.replyMutationCalls, hasLength(1));
      gate.complete(confirmedReply);
      await Future.wait([first, duplicate]);

      expect(harness.state.items.single.replyCount, 1);
      expect(
        harness.state.threads[root.id]!.items.where(
          (item) => item.id == confirmedReply.id,
        ),
        hasLength(1),
      );
      expect(repository.commentCalls, hasLength(1));
    },
  );

  test('Like is optimistic and rapid calls share one mutation', () async {
    final root = comment('root');
    final gate = Completer<MovieComment>();
    final repository = FakeCommentRepository(
      onComments: (_, _) async => CommentPage(items: [root], totalCount: 1),
    )..onSetLiked = (_, _) => gate.future;
    final harness = await _harness(repository);

    final first = harness.controller.toggleLike(root);
    final duplicate = harness.controller.toggleLike(root);

    expect(identical(first, duplicate), isTrue);
    expect(harness.state.items.single.likedByViewer, isTrue);
    expect(harness.state.items.single.likeCount, 1);
    expect(harness.state.pendingLikeIds, {root.id});
    expect(repository.likeCalls, [(root.id, true)]);

    gate.complete(root.copyWith(likedByViewer: true, likeCount: 1));
    await Future.wait([first, duplicate]);
    expect(harness.state.items.single.likedByViewer, isTrue);
    expect(harness.state.pendingLikeIds, isEmpty);
    expect(repository.commentCalls, hasLength(1));
  });

  test('Unlike is optimistic after one tap', () async {
    final root = comment('root', likedByViewer: true, likeCount: 1);
    final gate = Completer<MovieComment>();
    final repository = FakeCommentRepository(
      onComments: (_, _) async => CommentPage(items: [root], totalCount: 1),
    )..onSetLiked = (_, _) => gate.future;
    final harness = await _harness(repository);

    final operation = harness.controller.toggleLike(root);
    expect(harness.state.items.single.likedByViewer, isFalse);
    expect(harness.state.items.single.likeCount, 0);
    expect(repository.likeCalls, [(root.id, false)]);

    gate.complete(root.copyWith(likedByViewer: false, likeCount: 0));
    await operation;
    expect(harness.state.pendingLikeIds, isEmpty);
  });

  test('failed optimistic Like rolls back without refetching', () async {
    final root = comment('root');
    final gate = Completer<MovieComment>();
    final repository = FakeCommentRepository(
      onComments: (_, _) async => CommentPage(items: [root], totalCount: 1),
    )..onSetLiked = (_, _) => gate.future;
    final harness = await _harness(repository);

    final operation = harness.controller.toggleLike(root);
    expect(harness.state.items.single.likedByViewer, isTrue);
    expect(harness.state.items.single.likeCount, 1);

    gate.completeError(StateError('rejected'));
    await expectLater(operation, throwsStateError);
    expect(harness.state.items.single.likedByViewer, isFalse);
    expect(harness.state.items.single.likeCount, 0);
    expect(harness.state.pendingLikeIds, isEmpty);
    expect(repository.likeCalls, hasLength(1));
    expect(repository.commentCalls, hasLength(1));
  });

  test(
    'edit, delete, and report update locally without feed refetch',
    () async {
      final owned = comment('owned', ownedByViewer: true);
      final repository = FakeCommentRepository(
        onComments: (_, _) async => CommentPage(items: [owned], totalCount: 1),
      );
      repository.onEdit = (_, body) async =>
          owned.copyWith(body: body, edited: true);
      repository.onDelete = (_) async =>
          owned.copyWith(body: 'Comment deleted', deleted: true, edited: false);
      repository.onReport = (_, _) async {};
      final harness = await _harness(repository);

      await harness.controller.edit(owned, 'Edited');
      expect(harness.state.items.single.body, 'Edited');
      await harness.controller.report(owned, CommentReportReason.spam);
      expect(repository.reportCalls, [(owned.id, CommentReportReason.spam)]);
      await harness.controller.delete(harness.state.items.single);
      expect(harness.state.items.single.deleted, isTrue);
      expect(harness.state.items.single.body, 'Comment deleted');
      expect(repository.commentCalls, hasLength(1));
    },
  );

  test('failed refinement preserves loaded comments', () async {
    final existing = comment('existing');
    var calls = 0;
    final repository = FakeCommentRepository(
      onComments: (sort, _) async {
        calls++;
        if (calls > 1) throw StateError('offline');
        return CommentPage(items: [existing], totalCount: 1);
      },
    );
    final harness = await _harness(repository);

    await harness.controller.switchSort(CommentSort.top);

    expect(harness.state.items.single.id, existing.id);
    expect(harness.state.sort, CommentSort.top);
    expect(harness.state.refreshFailed, isTrue);
  });

  test('latest sort wins when older response completes last', () async {
    final initial = comment('initial');
    final topResult = comment('top');
    final newestResult = comment('newest');
    final topGate = Completer<CommentPage>();
    var newestCalls = 0;
    final repository = FakeCommentRepository(
      onComments: (sort, _) {
        if (sort == CommentSort.top) return topGate.future;
        newestCalls++;
        return Future.value(
          CommentPage(
            items: [newestCalls == 1 ? initial : newestResult],
            totalCount: 1,
          ),
        );
      },
    );
    final harness = await _harness(repository);

    final oldRequest = harness.controller.switchSort(CommentSort.top);
    await Future<void>.delayed(Duration.zero);
    await harness.controller.switchSort(CommentSort.newest, force: true);
    topGate.complete(CommentPage(items: [topResult], totalCount: 1));
    await oldRequest;

    expect(harness.state.sort, CommentSort.newest);
    expect(harness.state.items.single.id, newestResult.id);
  });

  test('confirmed mutations retain deterministic Top ordering', () async {
    final popular = comment('popular', likeCount: 2);
    final rising = comment('rising', likeCount: 1);
    final repository = FakeCommentRepository(
      onComments: (sort, _) async => CommentPage(
        items: sort == CommentSort.top ? [popular, rising] : [rising, popular],
        totalCount: 2,
      ),
    )..onSetLiked = (_, _) async => rising.copyWith(likeCount: 3);
    final harness = await _harness(repository);
    await harness.controller.switchSort(CommentSort.top);

    await harness.controller.toggleLike(rising);

    expect(harness.state.items.map((item) => item.id), ['rising', 'popular']);
  });

  test(
    'reply pagination retains loaded replies and deduplicates IDs',
    () async {
      final root = comment('root', replyCount: 2);
      final firstReply = comment('reply-1', parentCommentId: root.id);
      final secondReply = comment('reply-2', parentCommentId: root.id);
      final repository = FakeCommentRepository(
        onComments: (_, _) async => CommentPage(items: [root], totalCount: 1),
        onReplies: (_, cursor) async => cursor == null
            ? CommentPage(items: [firstReply], nextCursor: 'next')
            : CommentPage(items: [firstReply, secondReply]),
      );
      final harness = await _harness(repository);

      await harness.controller.loadReplies(root.id);
      await harness.controller.loadMoreReplies(root.id);

      expect(harness.state.threads[root.id]!.items.map((item) => item.id), [
        'reply-1',
        'reply-2',
      ]);
      expect(repository.replyCalls, hasLength(2));
    },
  );
}

SocialMediaAsset _gif(String id) => SocialMediaAsset(
  type: SocialMediaAssetType.gif,
  source: SocialMediaSource.tenor,
  mediaId: id,
  previewRef: 'https://invalid.example.test/$id.gif',
  mediaRef: 'https://invalid.example.test/$id-full.gif',
  width: 320,
  height: 180,
);

ProviderContainer _container(FakeCommentRepository repository) =>
    ProviderContainer(
      overrides: [commentRepositoryProvider.overrideWithValue(repository)],
    );

Future<_Harness> _harness(FakeCommentRepository repository) async {
  final container = _container(repository);
  final provider = movieCommentsProvider(_key());
  final subscription = container.listen(provider, (_, _) {});
  addTearDown(subscription.close);
  addTearDown(container.dispose);
  final value = await container.read(provider.future);
  return _Harness(container, value);
}

class _Harness {
  const _Harness(this.container, this.value);

  final ProviderContainer container;
  final MovieCommentsState value;

  MovieCommentsController get controller =>
      container.read(movieCommentsProvider(_key()).notifier);
  MovieCommentsState get state =>
      container.read(movieCommentsProvider(_key())).requireValue;
}
