import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../profile/presentation/widgets/profile_avatar.dart';
import '../application/message_controller.dart';
import '../domain/message_models.dart';
import 'private_conversation_screen.dart';

class MessagesScreen extends ConsumerStatefulWidget {
  const MessagesScreen({super.key});

  @override
  ConsumerState<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends ConsumerState<MessagesScreen> {
  String? _openingConversationId;

  @override
  void initState() {
    super.initState();
    scheduleMicrotask(() {
      if (mounted) unawaited(ref.read(messagesProvider.notifier).refresh());
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(messagingOwnerProvider, (previous, next) {
      if (previous != next && next != null) {
        scheduleMicrotask(() {
          if (mounted) {
            unawaited(ref.read(messagesProvider.notifier).refresh());
          }
        });
      }
    });
    final state = ref.watch(messagesProvider);
    final controller = ref.read(messagesProvider.notifier);
    final leading = <Widget>[
      if (state.loading) const LinearProgressIndicator(),
      if (state.error != null) ...[
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'We couldn’t load your conversations. Check your connection and retry.',
          ),
        ),
        TextButton(onPressed: controller.refresh, child: const Text('Retry')),
      ],
      if (state.loaded && state.items.isEmpty)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            children: [
              Icon(Icons.forum_outlined, size: 44),
              SizedBox(height: 12),
              Text('No conversations yet.', textAlign: TextAlign.center),
              SizedBox(height: 6),
              Text(
                'Connect with someone from the TOBY TV community to start chatting.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      if (state.loading && state.items.isEmpty) const _InboxLoadingRows(),
    ];
    final trailing = <Widget>[
      if (state.loadingMore) const Center(child: CircularProgressIndicator()),
      if (state.nextCursor != null)
        TextButton(
          onPressed: state.loadingMore ? null : controller.loadMore,
          child: const Text('Load more'),
        ),
    ];
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF03060A)
          : context.tobyColors.pageBackground,
      appBar: AppBar(
        title: const Text('Messages'),
        actions: [
          IconButton(
            tooltip: 'Refresh messages',
            onPressed: state.loading ? null : controller.refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: controller.refresh,
          child: ListView.builder(
            key: const ValueKey('messages-list'),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: leading.length + state.items.length + trailing.length,
            itemBuilder: (context, index) {
              if (index < leading.length) return _readingWidth(leading[index]);
              final itemIndex = index - leading.length;
              if (itemIndex < state.items.length) {
                final item = state.items[itemIndex];
                return _readingWidth(
                  _ConversationRow(
                    key: ValueKey(item.id),
                    item: item,
                    onTap: () => _openConversation(item, controller),
                  ),
                );
              }
              return _readingWidth(trailing[itemIndex - state.items.length]);
            },
          ),
        ),
      ),
    );
  }

  Widget _readingWidth(Widget child) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 760),
      child: child,
    ),
  );

  Future<void> _openConversation(
    ConversationSummary item,
    MessagesController controller,
  ) async {
    if (_openingConversationId != null || !mounted) return;
    _openingConversationId = item.id;
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => PrivateConversationScreen(
            publicProfileId: item.peer.publicProfileId,
            initialPeer: item.peer,
            onMessageSent: (message) =>
                controller.mergeSent(item.peer.publicProfileId, message),
          ),
        ),
      );
    } finally {
      if (mounted && _openingConversationId == item.id) {
        _openingConversationId = null;
      }
    }
  }
}

class _InboxLoadingRows extends StatelessWidget {
  const _InboxLoadingRows();

  @override
  Widget build(BuildContext context) => Column(
    children: List.generate(
      5,
      (index) => Container(
        height: 70,
        margin: EdgeInsets.only(bottom: index == 4 ? 0 : 1),
        decoration: BoxDecoration(
          color: context.tobyColors.layeredSurface,
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    ),
  );
}

class _ConversationRow extends StatelessWidget {
  const _ConversationRow({super.key, required this.item, required this.onTap});

  final ConversationSummary item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(
        bottom: BorderSide(
          color: context.tobyColors.subtleBorder.withValues(alpha: 0.44),
        ),
      ),
    ),
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
      leading: ProfileAvatar(
        identityKey: item.peer.publicProfileId,
        name: item.peer.displayName,
        avatarRef: item.peer.avatarRef,
        size: 48,
        showBorder: false,
      ),
      title: Text(
        item.peer.displayName,
        style: TextStyle(
          fontWeight: item.unreadCount > 0 ? FontWeight.w800 : FontWeight.w600,
        ),
      ),
      subtitle: Text(
        item.latestMessage.previewLabel,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            _shortTime(item.updatedAt),
            style: TextStyle(
              color: item.unreadCount > 0
                  ? Theme.of(context).colorScheme.primary
                  : context.tobyColors.subduedText,
              fontSize: 12,
            ),
          ),
          if (item.unreadCount > 0) ...[
            const SizedBox(height: 6),
            Container(
              key: ValueKey('conversation-unread-${item.id}'),
              constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                item.unreadCount > 99 ? '99+' : '${item.unreadCount}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ],
      ),
      onTap: onTap,
    ),
  );
}

String _shortTime(DateTime value) {
  final local = value.toLocal();
  final now = DateTime.now();
  if (now.year == local.year &&
      now.month == local.month &&
      now.day == local.day) {
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.hour}:$minute';
  }
  return '${local.day}/${local.month}';
}
