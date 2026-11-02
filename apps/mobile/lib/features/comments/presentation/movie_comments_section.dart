import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../profile/presentation/widgets/profile_avatar.dart';
import '../../profile/presentation/public_profile_screen.dart';
import '../../social_media/domain/social_media_asset.dart';
import '../../social_media/presentation/social_media_picker.dart';
import '../application/comment_controller.dart';
import '../domain/comment_models.dart';

CommentThreadKey _threadKey(String contentId, String? ownerKey) =>
    CommentThreadKey(contentId: contentId, ownerKey: ownerKey ?? 'signed-out');

class MovieCommentsSection extends ConsumerStatefulWidget {
  const MovieCommentsSection({
    required this.titleId,
    this.semanticLabel = 'Movie comments',
    super.key,
  });

  final String titleId;
  final String semanticLabel;

  @override
  ConsumerState<MovieCommentsSection> createState() =>
      _MovieCommentsSectionState();
}

class _MovieCommentsSectionState extends ConsumerState<MovieCommentsSection> {
  final _composer = TextEditingController();
  var _posting = false;
  SocialMediaAsset? _selectedMedia;

  @override
  void dispose() {
    _composer.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    final body = _composer.text.trim();
    if ((body.isEmpty && _selectedMedia == null) || _posting) return;
    final media = _selectedMedia;
    setState(() => _posting = true);
    try {
      await ref
          .read(
            movieCommentsProvider(
              _threadKey(widget.titleId, ref.read(commentDraftOwnerProvider)),
            ).notifier,
          )
          .post(body, media: media);
      _composer.clear();
      if (mounted) {
        setState(() => _selectedMedia = null);
        FocusScope.of(context).unfocus();
      }
    } catch (_) {
      if (mounted) _message('Your comment could not be posted. Try again.');
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  void _message(String value) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(value)));

  @override
  Widget build(BuildContext context) {
    ref.listen(commentDraftOwnerProvider, (previous, next) {
      if (previous != null && previous != next && mounted) {
        _composer.clear();
        setState(() => _selectedMedia = null);
      }
    });
    final threadProvider = movieCommentsProvider(
      _threadKey(widget.titleId, ref.watch(commentDraftOwnerProvider)),
    );
    final phase = ref.watch(
      threadProvider.select((comments) {
        if (comments.value != null) return _CommentsPhase.loaded;
        return comments.hasError
            ? _CommentsPhase.error
            : _CommentsPhase.loading;
      }),
    );
    return Semantics(
      container: true,
      label: widget.semanticLabel,
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.extraLarge),
        child: switch (phase) {
          _CommentsPhase.loading => const _CommentsLoading(),
          _CommentsPhase.error => _CommentsInitialError(
            onRetry: () => ref.read(threadProvider.notifier).retry(),
          ),
          _CommentsPhase.loaded => Column(
            key: const ValueKey('movie-comments-section'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CommentsHeaderView(titleId: widget.titleId),
              const SizedBox(height: AppSpacing.extraSmall),
              Text(
                'Join the conversation without leaving the movie.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: context.tobyColors.secondaryText,
                ),
              ),
              const SizedBox(height: AppSpacing.medium),
              TextField(
                key: const ValueKey('comment-composer'),
                controller: _composer,
                enabled: !_posting,
                minLines: 2,
                maxLines: 5,
                maxLength: 2000,
                textCapitalization: TextCapitalization.sentences,
                textAlignVertical: TextAlignVertical.top,
                decoration: InputDecoration(
                  labelText: 'Add a comment',
                  hintText: 'Share something respectful…',
                  // Keep the visual affordance centered in the composer while
                  // TextField continues to align multi-line comment text at
                  // the top of its editable area.
                  prefixIcon: const Align(
                    alignment: Alignment.center,
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Icon(Icons.mode_comment_outlined),
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  alignLabelWithHint: true,
                ),
              ),
              if (_selectedMedia != null)
                _SelectedCommentMedia(
                  key: const ValueKey('comment-selected-media'),
                  asset: _selectedMedia!,
                  onRemove: _posting
                      ? null
                      : () => setState(() => _selectedMedia = null),
                ),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.small,
                runSpacing: AppSpacing.extraSmall,
                children: [
                  TextButton.icon(
                    key: const ValueKey('comment-add-media'),
                    onPressed: _posting
                        ? null
                        : () async {
                            final selected = await showSocialMediaPicker(
                              context,
                            );
                            if (selected != null && mounted) {
                              setState(() => _selectedMedia = selected);
                            }
                          },
                    icon: const Icon(Icons.gif_box_outlined),
                    label: const Text('GIF or sticker'),
                  ),
                  FilledButton(
                    key: const ValueKey('post-comment'),
                    onPressed: _posting ? null : _post,
                    child: Text(_posting ? 'Posting…' : 'Post'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.medium),
              _CommentsFeed(titleId: widget.titleId, onMessage: _message),
            ],
          ),
        },
      ),
    );
  }
}

/// Episode threads deliberately reuse the established comments widget and its
/// profile, reply, reaction, edit, delete and report flows. Only the initial
/// list/create transport changes to the dedicated episode endpoints.
class EpisodeCommentsSection extends ConsumerWidget {
  const EpisodeCommentsSection({required this.episodeId, super.key});

  final String episodeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = _threadKey(episodeId, ref.watch(commentDraftOwnerProvider));
    return ProviderScope(
      overrides: [
        movieCommentsProvider(
          key,
        ).overrideWith(() => EpisodeCommentsController(key)),
      ],
      child: MovieCommentsSection(
        titleId: episodeId,
        semanticLabel: 'Episode comments',
      ),
    );
  }
}

enum _CommentsPhase { loading, error, loaded }

class _CommentsHeaderView extends ConsumerWidget {
  const _CommentsHeaderView({required this.titleId});

  final String titleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final threadProvider = movieCommentsProvider(
      _threadKey(titleId, ref.watch(commentDraftOwnerProvider)),
    );
    final header = ref.watch(
      threadProvider.select((comments) {
        final state = comments.value;
        return state == null
            ? null
            : (
                count: state.totalCount,
                sort: state.sort,
                refreshing: state.isRefreshing,
              );
      }),
    );
    if (header == null) return const SizedBox.shrink();
    return _CommentsHeader(
      count: header.count,
      sort: header.sort,
      refreshing: header.refreshing,
      onSort: (sort) => ref.read(threadProvider.notifier).switchSort(sort),
    );
  }
}

class _CommentsFeed extends ConsumerWidget {
  const _CommentsFeed({required this.titleId, required this.onMessage});

  final String titleId;
  final ValueChanged<String> onMessage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final threadProvider = movieCommentsProvider(
      _threadKey(titleId, ref.watch(commentDraftOwnerProvider)),
    );
    final shape = ref.watch(
      threadProvider.select((comments) {
        final state = comments.value;
        return state == null
            ? null
            : (
                rootIds: state.items
                    .map((comment) => comment.id)
                    .join('\u0000'),
                refreshFailed: state.refreshFailed,
                nextCursor: state.nextCursor,
                isLoadingMore: state.isLoadingMore,
                loadMoreFailed: state.loadMoreFailed,
              );
      }),
    );
    if (shape == null) return const SizedBox.shrink();
    final rootIds = shape.rootIds.isEmpty
        ? const <String>[]
        : shape.rootIds.split('\u0000');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (shape.refreshFailed)
          _InlineFailure(
            message: 'Comments could not be refreshed.',
            onRetry: () => ref.read(threadProvider.notifier).retry(),
          ),
        if (rootIds.isEmpty)
          const _CommentsEmpty()
        else
          for (final commentId in rootIds) ...[
            _RootCommentRow(
              key: ValueKey('comment-row-$commentId'),
              titleId: titleId,
              commentId: commentId,
              onMessage: onMessage,
            ),
            const Divider(height: AppSpacing.large),
          ],
        if (shape.nextCursor != null)
          OutlinedButton(
            key: const ValueKey('comments-load-more'),
            onPressed: shape.isLoadingMore
                ? null
                : () => ref.read(threadProvider.notifier).loadMore(),
            child: Text(
              shape.isLoadingMore ? 'Loading…' : 'Load more comments',
            ),
          ),
        if (shape.loadMoreFailed)
          _InlineFailure(
            message: 'More comments could not be loaded.',
            onRetry: () => ref.read(threadProvider.notifier).loadMore(),
          ),
      ],
    );
  }
}

class _RootCommentRow extends ConsumerWidget {
  const _RootCommentRow({
    required this.titleId,
    required this.commentId,
    required this.onMessage,
    super.key,
  });

  final String titleId;
  final String commentId;
  final ValueChanged<String> onMessage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final threadProvider = movieCommentsProvider(
      _threadKey(titleId, ref.watch(commentDraftOwnerProvider)),
    );
    final row = ref.watch(
      threadProvider.select((comments) {
        final state = comments.value;
        MovieComment? comment;
        if (state != null) {
          for (final candidate in state.items) {
            if (candidate.id == commentId) {
              comment = candidate;
              break;
            }
          }
        }
        return (
          comment: comment,
          likePending: state?.pendingLikeIds.contains(commentId) ?? false,
          repliesExpanded: state?.threads.containsKey(commentId) ?? false,
        );
      }),
    );
    final comment = row.comment;
    if (comment == null) return const SizedBox.shrink();
    return _CommentTile(
      titleId: titleId,
      comment: comment,
      root: comment,
      repliesExpanded: row.repliesExpanded,
      likePending: row.likePending,
      onMessage: onMessage,
    );
  }
}

class _CommentsHeader extends StatelessWidget {
  const _CommentsHeader({
    required this.count,
    required this.sort,
    required this.refreshing,
    required this.onSort,
  });

  final int count;
  final CommentSort sort;
  final bool refreshing;
  final ValueChanged<CommentSort> onSort;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacing.small,
    runSpacing: AppSpacing.small,
    crossAxisAlignment: WrapCrossAlignment.center,
    alignment: WrapAlignment.spaceBetween,
    children: [
      Wrap(
        spacing: AppSpacing.extraSmall,
        runSpacing: AppSpacing.extraSmall,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Comments ($count)',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          if (refreshing) ...[
            const SizedBox(width: 10),
            const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ],
        ],
      ),
      SegmentedButton<CommentSort>(
        key: const ValueKey('comment-sort'),
        segments: [
          for (final value in CommentSort.values)
            ButtonSegment(value: value, label: Text(value.label)),
        ],
        selected: {sort},
        onSelectionChanged: (values) => onSort(values.single),
        showSelectedIcon: false,
      ),
    ],
  );
}

class _CommentTile extends ConsumerWidget {
  const _CommentTile({
    required this.titleId,
    required this.comment,
    required this.root,
    required this.onMessage,
    required this.likePending,
    this.repliesExpanded = false,
    this.reply = false,
  });

  final String titleId;
  final MovieComment comment;
  final MovieComment root;
  final ValueChanged<String> onMessage;
  final bool likePending;
  final bool repliesExpanded;
  final bool reply;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(
      movieCommentsProvider(
        _threadKey(titleId, ref.watch(commentDraftOwnerProvider)),
      ).notifier,
    );
    return Padding(
      key: ValueKey('comment-${comment.id}'),
      padding: EdgeInsets.only(left: reply ? AppSpacing.large : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CommentAvatar(
                author: comment.author,
                onTap: comment.author.publicProfileId == null
                    ? null
                    : () => _openPublicProfile(context),
                key: ValueKey('comment-author-avatar-${comment.id}'),
              ),
              const SizedBox(width: AppSpacing.small),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _CommentAuthorName(
                      author: comment.author,
                      onTap: comment.author.publicProfileId == null
                          ? null
                          : () => _openPublicProfile(context),
                      key: ValueKey('comment-author-name-${comment.id}'),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_relativeTime(comment.createdAt)}${comment.edited ? ' • edited' : ''}',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: context.tobyColors.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
              if (!comment.deleted)
                PopupMenuButton<_CommentMenuAction>(
                  tooltip: 'Comment actions',
                  onSelected: (action) =>
                      _handleMenu(context, controller, action),
                  itemBuilder: (_) => comment.ownedByViewer
                      ? const [
                          PopupMenuItem(
                            value: _CommentMenuAction.edit,
                            child: Text('Edit'),
                          ),
                          PopupMenuItem(
                            value: _CommentMenuAction.delete,
                            child: Text('Delete'),
                          ),
                        ]
                      : const [
                          PopupMenuItem(
                            value: _CommentMenuAction.report,
                            child: Text('Report'),
                          ),
                        ],
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.small),
          Text(
            comment.body,
            style: TextStyle(
              height: 1.4,
              fontStyle: comment.deleted ? FontStyle.italic : null,
              color: comment.deleted ? context.tobyColors.secondaryText : null,
            ),
          ),
          if (comment.media != null && !comment.deleted) ...[
            if (comment.body.isNotEmpty)
              const SizedBox(height: AppSpacing.small),
            _CommentMedia(asset: comment.media!),
          ],
          if (!comment.deleted) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              children: [
                TextButton.icon(
                  key: ValueKey('comment-like-${comment.id}'),
                  onPressed: likePending
                      ? null
                      : () => _run(
                          controller.toggleLike(comment),
                          'The like could not be updated.',
                        ),
                  icon: Icon(
                    comment.likedByViewer
                        ? Icons.thumb_up_rounded
                        : Icons.thumb_up_outlined,
                    size: 18,
                  ),
                  label: Text('${comment.likeCount}'),
                ),
                TextButton(
                  key: ValueKey('comment-reply-${comment.id}'),
                  onPressed: () => _reply(context, controller),
                  child: const Text('Reply'),
                ),
              ],
            ),
          ],
          if (!reply && comment.replyCount > 0) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: ValueKey('comment-replies-${comment.id}'),
                onPressed: !repliesExpanded
                    ? () => controller.loadReplies(comment.id)
                    : null,
                icon: const Icon(Icons.keyboard_arrow_down_rounded),
                label: Text(
                  !repliesExpanded
                      ? '${comment.replyCount} ${comment.replyCount == 1 ? 'reply' : 'replies'}'
                      : 'Replies',
                ),
              ),
            ),
            if (repliesExpanded) _Replies(titleId: titleId, root: root),
          ],
        ],
      ),
    );
  }

  Future<void> _reply(
    BuildContext context,
    MovieCommentsController controller,
  ) async {
    await _commentDialog(
      context,
      title: 'Reply',
      allowMediaPicker: true,
      onSubmit: (body, media, _) => controller.reply(root, body, media: media),
    );
  }

  void _openPublicProfile(BuildContext context) {
    final publicProfileId = comment.author.publicProfileId;
    if (publicProfileId == null) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PublicProfileScreen(publicProfileId: publicProfileId),
      ),
    );
  }

  Future<void> _handleMenu(
    BuildContext context,
    MovieCommentsController controller,
    _CommentMenuAction action,
  ) async {
    switch (action) {
      case _CommentMenuAction.edit:
        await _commentDialog(
          context,
          title: 'Edit comment',
          initialValue: comment.body,
          initialMedia: comment.media,
          onSubmit: (body, _, removeMedia) =>
              controller.edit(comment, body, removeMedia: removeMedia),
        );
      case _CommentMenuAction.delete:
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Delete comment?'),
            content: const Text(
              'Replies will remain under a “Comment deleted” placeholder.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        );
        if (confirmed == true) {
          await _run(
            controller.delete(comment),
            'Your comment could not be deleted.',
          );
        }
      case _CommentMenuAction.report:
        final reason = await showDialog<CommentReportReason>(
          context: context,
          builder: (dialogContext) => SimpleDialog(
            title: const Text('Report comment'),
            children: [
              for (final value in CommentReportReason.values)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(dialogContext, value),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(value.label),
                  ),
                ),
            ],
          ),
        );
        if (reason != null) {
          try {
            await controller.report(comment, reason);
            onMessage('Comment reported for review.');
          } catch (_) {
            onMessage('The report could not be submitted.');
          }
        }
    }
  }

  Future<void> _run(Future<void> operation, String failure) async {
    try {
      await operation;
    } catch (_) {
      onMessage(failure);
    }
  }
}

class _Replies extends ConsumerWidget {
  const _Replies({required this.titleId, required this.root});

  final String titleId;
  final MovieComment root;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final threadProvider = movieCommentsProvider(
      _threadKey(titleId, ref.watch(commentDraftOwnerProvider)),
    );
    final replies = ref.watch(
      threadProvider.select((comments) {
        final state = comments.value;
        final thread = state?.threads[root.id];
        final pendingIds = thread == null || state == null
            ? ''
            : thread.items
                  .where((comment) => state.pendingLikeIds.contains(comment.id))
                  .map((comment) => comment.id)
                  .join('\u0000');
        return (thread: thread, pendingIds: pendingIds);
      }),
    );
    final thread = replies.thread;
    if (thread == null || thread.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.small),
        child: LinearProgressIndicator(),
      );
    }
    final pendingLikeIds = replies.pendingIds.isEmpty
        ? const <String>{}
        : replies.pendingIds.split('\u0000').toSet();
    final controller = ref.read(threadProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (thread.failed && thread.items.isEmpty)
          _InlineFailure(
            message: 'Replies could not be loaded.',
            onRetry: () => controller.loadReplies(root.id, force: true),
          ),
        for (final comment in thread.items)
          _CommentTile(
            titleId: titleId,
            comment: comment,
            root: root,
            reply: true,
            likePending: pendingLikeIds.contains(comment.id),
            onMessage: (message) => ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(message))),
          ),
        if (thread.nextCursor != null)
          TextButton(
            key: ValueKey('replies-load-more-${root.id}'),
            onPressed: thread.isLoadingMore
                ? null
                : () => controller.loadMoreReplies(root.id),
            child: Text(
              thread.isLoadingMore ? 'Loading…' : 'Load more replies',
            ),
          ),
        if (thread.failed && thread.items.isNotEmpty)
          _InlineFailure(
            message: 'More replies could not be loaded.',
            onRetry: () => controller.loadMoreReplies(root.id),
          ),
      ],
    );
  }
}

class _CommentAvatar extends StatelessWidget {
  const _CommentAvatar({required this.author, this.onTap, super.key});
  final CommentAuthor author;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    label: onTap == null ? null : 'Open ${author.displayName} profile',
    child: InkResponse(
      onTap: onTap,
      radius: 28,
      child: SizedBox.square(
        dimension: 48,
        child: Center(
          child: ProfileAvatar(
            name: author.displayName,
            avatarRef: author.avatarRef,
            size: 40,
            showBorder: false,
          ),
        ),
      ),
    ),
  );
}

class _CommentAuthorName extends StatelessWidget {
  const _CommentAuthorName({
    required this.author,
    required this.onTap,
    super.key,
  });

  final CommentAuthor author;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final name = Text(
      author.displayName,
      style: const TextStyle(fontWeight: FontWeight.w800),
    );
    if (onTap == null) return name;
    return Semantics(
      button: true,
      label: 'Open ${author.displayName} profile',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(alignment: Alignment.centerLeft, child: name),
        ),
      ),
    );
  }
}

class _CommentsLoading extends StatelessWidget {
  const _CommentsLoading();

  @override
  Widget build(BuildContext context) => const Padding(
    key: ValueKey('comments-loading'),
    padding: EdgeInsets.symmetric(vertical: AppSpacing.large),
    child: Center(child: CircularProgressIndicator()),
  );
}

class _CommentsInitialError extends StatelessWidget {
  const _CommentsInitialError({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => _InlineFailure(
    key: const ValueKey('comments-error'),
    message: 'Comments are unavailable right now.',
    onRetry: onRetry,
  );
}

class _CommentsEmpty extends StatelessWidget {
  const _CommentsEmpty();

  @override
  Widget build(BuildContext context) => Padding(
    key: const ValueKey('comments-empty'),
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.large),
    child: Text(
      'No comments yet. Start the conversation.',
      textAlign: TextAlign.center,
      style: TextStyle(color: context.tobyColors.secondaryText),
    ),
  );
}

class _InlineFailure extends StatelessWidget {
  const _InlineFailure({
    required this.message,
    required this.onRetry,
    super.key,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(message)),
      TextButton(onPressed: onRetry, child: const Text('Retry')),
    ],
  );
}

enum _CommentMenuAction { edit, delete, report }

Future<void> _commentDialog(
  BuildContext context, {
  required String title,
  String initialValue = '',
  SocialMediaAsset? initialMedia,
  bool allowMediaPicker = false,
  required Future<void> Function(
    String body,
    SocialMediaAsset? media,
    bool removeMedia,
  )
  onSubmit,
}) => showDialog<void>(
  context: context,
  builder: (_) => _CommentBodyDialog(
    title: title,
    initialValue: initialValue,
    initialMedia: initialMedia,
    allowMediaPicker: allowMediaPicker,
    onSubmit: onSubmit,
  ),
);

class _CommentBodyDialog extends StatefulWidget {
  const _CommentBodyDialog({
    required this.title,
    required this.initialValue,
    required this.initialMedia,
    required this.allowMediaPicker,
    required this.onSubmit,
  });

  final String title;
  final String initialValue;
  final SocialMediaAsset? initialMedia;
  final bool allowMediaPicker;
  final Future<void> Function(
    String body,
    SocialMediaAsset? media,
    bool removeMedia,
  )
  onSubmit;

  @override
  State<_CommentBodyDialog> createState() => _CommentBodyDialogState();
}

class _CommentBodyDialogState extends State<_CommentBodyDialog> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  SocialMediaAsset? _media;
  var _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
    _focusNode = FocusNode();
    _media = widget.initialMedia;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const ValueKey('comment-body-dialog'),
    title: Text(widget.title),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const ValueKey('comment-body-field'),
            controller: _controller,
            focusNode: _focusNode,
            autofocus: true,
            minLines: 2,
            maxLines: 6,
            maxLength: 2000,
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
          if (_media != null)
            _SelectedCommentMedia(
              key: const ValueKey('reply-selected-media'),
              asset: _media!,
              onRemove: _submitting
                  ? null
                  : () => setState(() => _media = null),
            ),
          if (widget.allowMediaPicker)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('reply-add-media'),
                onPressed: _submitting
                    ? null
                    : () async {
                        final selected = await showSocialMediaPicker(context);
                        if (selected != null && mounted) {
                          setState(() => _media = selected);
                        }
                      },
                icon: const Icon(Icons.gif_box_outlined),
                label: const Text('GIF or sticker'),
              ),
            ),
          if (_error != null)
            Text(
              _error!,
              key: const ValueKey('comment-submit-error'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _submitting ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('comment-body-save'),
        onPressed: _submitting
            ? null
            : () async {
                final value = _controller.text.trim();
                if (value.isEmpty && _media == null) return;
                _focusNode.unfocus();
                setState(() {
                  _submitting = true;
                  _error = null;
                });
                try {
                  await widget.onSubmit(
                    value,
                    _media,
                    widget.initialMedia != null && _media == null,
                  );
                  if (context.mounted) Navigator.pop(context);
                } catch (_) {
                  if (mounted) {
                    setState(() {
                      _submitting = false;
                      _error =
                          'Could not save. Check your connection and try again.';
                    });
                  }
                }
              },
        child: Text(_submitting ? 'Saving…' : 'Save'),
      ),
    ],
  );
}

class _SelectedCommentMedia extends StatelessWidget {
  const _SelectedCommentMedia({
    required this.asset,
    required this.onRemove,
    super.key,
  });

  final SocialMediaAsset asset;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Stack(
      children: [
        _CommentMedia(asset: asset),
        Positioned(
          right: 0,
          top: 0,
          child: IconButton.filledTonal(
            key: const ValueKey('remove-comment-media'),
            tooltip: 'Remove media',
            onPressed: onRemove,
            icon: const Icon(Icons.close),
          ),
        ),
      ],
    ),
  );
}

class _CommentMedia extends StatelessWidget {
  const _CommentMedia({required this.asset});

  final SocialMediaAsset asset;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    key: ValueKey('comment-media-${asset.mediaId}'),
    constraints: BoxConstraints(
      maxWidth: asset.type == SocialMediaAssetType.sticker ? 180 : 320,
      maxHeight: asset.type == SocialMediaAssetType.sticker ? 180 : 260,
    ),
    child: SocialMediaPreview(asset: asset),
  );
}

String _relativeTime(DateTime value) {
  final elapsed = DateTime.now().toUtc().difference(value.toUtc());
  if (elapsed.inMinutes < 1) return 'Just now';
  if (elapsed.inHours < 1) return '${elapsed.inMinutes}m ago';
  if (elapsed.inDays < 1) return '${elapsed.inHours}h ago';
  if (elapsed.inDays < 30) return '${elapsed.inDays}d ago';
  if (elapsed.inDays < 365) return '${(elapsed.inDays / 30).floor()}mo ago';
  return '${(elapsed.inDays / 365).floor()}y ago';
}
