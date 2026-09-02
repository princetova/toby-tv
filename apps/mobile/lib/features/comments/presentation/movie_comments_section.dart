import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../profile/presentation/widgets/profile_avatar.dart';
import '../../profile/presentation/public_profile_screen.dart';
import '../application/comment_controller.dart';
import '../domain/comment_models.dart';

class MovieCommentsSection extends ConsumerStatefulWidget {
  const MovieCommentsSection({required this.titleId, super.key});

  final String titleId;

  @override
  ConsumerState<MovieCommentsSection> createState() =>
      _MovieCommentsSectionState();
}

class _MovieCommentsSectionState extends ConsumerState<MovieCommentsSection> {
  final _composer = TextEditingController();
  var _posting = false;

  @override
  void dispose() {
    _composer.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    final body = _composer.text.trim();
    if (body.isEmpty || _posting) return;
    setState(() => _posting = true);
    try {
      await ref.read(movieCommentsProvider(widget.titleId).notifier).post(body);
      _composer.clear();
      if (mounted) FocusScope.of(context).unfocus();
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
    final comments = ref.watch(movieCommentsProvider(widget.titleId));
    return Semantics(
      container: true,
      label: 'Movie comments',
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.extraLarge),
        child: comments.when(
          loading: () => const _CommentsLoading(),
          error: (_, _) => _CommentsInitialError(
            onRetry: () => ref
                .read(movieCommentsProvider(widget.titleId).notifier)
                .retry(),
          ),
          data: (state) => Column(
            key: const ValueKey('movie-comments-section'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CommentsHeader(
                count: state.totalCount,
                sort: state.sort,
                refreshing: state.isRefreshing,
                onSort: (sort) => ref
                    .read(movieCommentsProvider(widget.titleId).notifier)
                    .switchSort(sort),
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
                decoration: const InputDecoration(
                  labelText: 'Add a comment',
                  hintText: 'Share something respectful…',
                  border: OutlineInputBorder(),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  key: const ValueKey('post-comment'),
                  onPressed: _posting ? null : _post,
                  child: Text(_posting ? 'Posting…' : 'Post'),
                ),
              ),
              if (state.refreshFailed)
                _InlineFailure(
                  message: 'Comments could not be refreshed.',
                  onRetry: () => ref
                      .read(movieCommentsProvider(widget.titleId).notifier)
                      .retry(),
                ),
              const SizedBox(height: AppSpacing.medium),
              if (state.items.isEmpty)
                const _CommentsEmpty()
              else
                for (final comment in state.items) ...[
                  _CommentTile(
                    titleId: widget.titleId,
                    comment: comment,
                    root: comment,
                    thread: state.threads[comment.id],
                    likePending: state.pendingLikeIds.contains(comment.id),
                    onMessage: _message,
                  ),
                  const Divider(height: AppSpacing.large),
                ],
              if (state.nextCursor != null)
                OutlinedButton(
                  key: const ValueKey('comments-load-more'),
                  onPressed: state.isLoadingMore
                      ? null
                      : () => ref
                            .read(
                              movieCommentsProvider(widget.titleId).notifier,
                            )
                            .loadMore(),
                  child: Text(
                    state.isLoadingMore ? 'Loading…' : 'Load more comments',
                  ),
                ),
              if (state.loadMoreFailed)
                _InlineFailure(
                  message: 'More comments could not be loaded.',
                  onRetry: () => ref
                      .read(movieCommentsProvider(widget.titleId).notifier)
                      .loadMore(),
                ),
            ],
          ),
        ),
      ),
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
      Row(
        mainAxisSize: MainAxisSize.min,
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
    this.thread,
    this.reply = false,
  });

  final String titleId;
  final MovieComment comment;
  final MovieComment root;
  final CommentThreadState? thread;
  final ValueChanged<String> onMessage;
  final bool likePending;
  final bool reply;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(movieCommentsProvider(titleId).notifier);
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
                onPressed: thread == null
                    ? () => controller.loadReplies(comment.id)
                    : null,
                icon: const Icon(Icons.keyboard_arrow_down_rounded),
                label: Text(
                  thread == null
                      ? '${comment.replyCount} ${comment.replyCount == 1 ? 'reply' : 'replies'}'
                      : 'Replies',
                ),
              ),
            ),
            if (thread != null) _Replies(titleId: titleId, root: root),
          ],
        ],
      ),
    );
  }

  Future<void> _reply(
    BuildContext context,
    MovieCommentsController controller,
  ) async {
    final body = await _bodyDialog(context, title: 'Reply');
    if (body == null) return;
    await _run(controller.reply(root, body), 'Your reply could not be posted.');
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
        final body = await _bodyDialog(
          context,
          title: 'Edit comment',
          initialValue: comment.body,
        );
        if (body != null) {
          await _run(
            controller.edit(comment, body),
            'Your comment could not be edited.',
          );
        }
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
    final state = ref.watch(movieCommentsProvider(titleId)).value;
    final thread = state?.threads[root.id];
    if (thread == null || thread.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.small),
        child: LinearProgressIndicator(),
      );
    }
    final controller = ref.read(movieCommentsProvider(titleId).notifier);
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
            likePending: state?.pendingLikeIds.contains(comment.id) ?? false,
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

Future<String?> _bodyDialog(
  BuildContext context, {
  required String title,
  String initialValue = '',
}) => showDialog<String>(
  context: context,
  builder: (_) => _CommentBodyDialog(title: title, initialValue: initialValue),
);

class _CommentBodyDialog extends StatefulWidget {
  const _CommentBodyDialog({required this.title, required this.initialValue});

  final String title;
  final String initialValue;

  @override
  State<_CommentBodyDialog> createState() => _CommentBodyDialogState();
}

class _CommentBodyDialogState extends State<_CommentBodyDialog> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
    _focusNode = FocusNode();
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
    content: TextField(
      key: const ValueKey('comment-body-field'),
      controller: _controller,
      focusNode: _focusNode,
      autofocus: true,
      minLines: 2,
      maxLines: 6,
      maxLength: 2000,
      decoration: const InputDecoration(border: OutlineInputBorder()),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('comment-body-save'),
        onPressed: () {
          final value = _controller.text.trim();
          if (value.isEmpty) return;
          _focusNode.unfocus();
          Navigator.pop(context, value);
        },
        child: const Text('Save'),
      ),
    ],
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
