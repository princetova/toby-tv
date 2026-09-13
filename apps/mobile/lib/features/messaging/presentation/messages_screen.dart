import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
        Text(state.error!),
        TextButton(onPressed: controller.refresh, child: const Text('Retry')),
      ],
      if (state.loaded && state.items.isEmpty)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text('No conversations yet.', textAlign: TextAlign.center),
        ),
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
            padding: const EdgeInsets.all(20),
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: leading.length + state.items.length + trailing.length,
            itemBuilder: (context, index) {
              if (index < leading.length) return leading[index];
              final itemIndex = index - leading.length;
              if (itemIndex < state.items.length) {
                final item = state.items[itemIndex];
                return _ConversationRow(
                  key: ValueKey(item.id),
                  item: item,
                  onMessageSent: (message) =>
                      controller.mergeSent(item.peer.publicProfileId, message),
                );
              }
              return trailing[itemIndex - state.items.length];
            },
          ),
        ),
      ),
    );
  }
}

class _ConversationRow extends StatelessWidget {
  const _ConversationRow({
    super.key,
    required this.item,
    required this.onMessageSent,
  });

  final ConversationSummary item;
  final ValueChanged<PrivateTextMessage> onMessageSent;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: ProfileAvatar(
      identityKey: item.peer.publicProfileId,
      name: item.peer.displayName,
      avatarRef: item.peer.avatarRef,
      size: 48,
    ),
    title: Text(item.peer.displayName),
    subtitle: Text(
      item.latestMessage.previewLabel,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (item.unreadCount > 0) ...[
          Container(
            key: ValueKey('conversation-unread-${item.id}'),
            width: item.unreadCount > 99 ? 36 : 22,
            height: 22,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Colors.redAccent,
              borderRadius: BorderRadius.all(Radius.circular(11)),
            ),
            child: Text(
              item.unreadCount > 99 ? '99+' : '${item.unreadCount}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Text(_shortTime(item.updatedAt)),
      ],
    ),
    onTap: () => Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PrivateConversationScreen(
          publicProfileId: item.peer.publicProfileId,
          initialPeer: item.peer,
          onMessageSent: onMessageSent,
        ),
      ),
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
