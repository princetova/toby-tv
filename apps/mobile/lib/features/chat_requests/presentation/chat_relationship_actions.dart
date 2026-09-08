import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../application/chat_request_controller.dart';
import '../domain/chat_request_models.dart';
import '../../messaging/presentation/private_conversation_screen.dart';

class ChatRelationshipActions extends ConsumerStatefulWidget {
  const ChatRelationshipActions({required this.publicProfileId, super.key});
  final String publicProfileId;
  @override
  ConsumerState<ChatRelationshipActions> createState() =>
      _ChatRelationshipActionsState();
}

class _ChatRelationshipActionsState
    extends ConsumerState<ChatRelationshipActions> {
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ChatRelationshipActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.publicProfileId != widget.publicProfileId) _load();
  }

  void _load() => scheduleMicrotask(() {
    if (mounted) {
      unawaited(
        ref
            .read(chatRequestsProvider.notifier)
            .loadRelationship(widget.publicProfileId),
      );
    }
  });
  @override
  Widget build(BuildContext context) {
    ref.listen(chatRequestsOwnerProvider, (previous, next) {
      if (previous != next) _load();
    });
    final view =
        ref.watch(
          chatRequestsProvider.select(
            (state) => state.relationships[widget.publicProfileId],
          ),
        ) ??
        const RelationshipView(loading: true);
    final busy = view.loading || view.pending;
    Widget button(String text, ChatRequestAction action) => OutlinedButton(
      onPressed: busy
          ? null
          : () => ref
                .read(chatRequestsProvider.notifier)
                .mutate(widget.publicProfileId, action),
      child: Text(text),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (busy)
          const LinearProgressIndicator(
            key: ValueKey('chat-relationship-pending'),
          ),
        if (view.error != null) ...[
          Text(view.error!, textAlign: TextAlign.center),
          TextButton(
            onPressed: busy ? null : _load,
            child: const Text('Retry connection status'),
          ),
        ],
        switch (view.value?.kind) {
          RelationshipKind.none => button(
            'Send Chat Request',
            ChatRequestAction.send,
          ),
          RelationshipKind.outgoingPending => Column(
            children: [
              const Text('Request pending'),
              button('Cancel Request', ChatRequestAction.cancel),
            ],
          ),
          RelationshipKind.incomingPending => Column(
            children: [
              const Text('Wants to connect'),
              Wrap(
                spacing: 12,
                children: [
                  button('Accept', ChatRequestAction.accept),
                  button('Decline', ChatRequestAction.decline),
                ],
              ),
            ],
          ),
          RelationshipKind.connected => Column(
            children: [
              const Chip(label: Text('Connected'), avatar: Icon(Icons.check)),
              FilledButton.icon(
                key: const ValueKey('open-private-message'),
                onPressed: busy
                    ? null
                    : () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => PrivateConversationScreen(
                            publicProfileId: widget.publicProfileId,
                          ),
                        ),
                      ),
                icon: const Icon(Icons.chat_bubble_outline_rounded),
                label: const Text('Message'),
              ),
            ],
          ),
          RelationshipKind.restricted => const Text(
            'Social actions are unavailable for this profile.',
            key: ValueKey('chat-relationship-restricted'),
            textAlign: TextAlign.center,
          ),
          RelationshipKind.self || null => const SizedBox.shrink(),
        },
        if (view.value != null && !busy)
          TextButton(
            onPressed: _load,
            child: const Text('Refresh connection status'),
          ),
      ],
    );
  }
}
