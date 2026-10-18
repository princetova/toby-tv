import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/theme/app_theme.dart';
import '../../profile/presentation/public_profile_screen.dart';
import '../../profile/presentation/widgets/profile_avatar.dart';
import '../application/chat_request_controller.dart';
import '../domain/chat_request_models.dart';

class ChatRequestsScreen extends ConsumerStatefulWidget {
  const ChatRequestsScreen({super.key});
  @override
  ConsumerState<ChatRequestsScreen> createState() => _ChatRequestsScreenState();
}

class _ChatRequestsScreenState extends ConsumerState<ChatRequestsScreen> {
  @override
  void initState() {
    super.initState();
    scheduleMicrotask(
      () => mounted
          ? unawaited(ref.read(chatRequestsProvider.notifier).refreshIncoming())
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(chatRequestsOwnerProvider, (previous, next) {
      if (previous != next) {
        scheduleMicrotask(() {
          if (mounted) {
            unawaited(
              ref.read(chatRequestsProvider.notifier).refreshIncoming(),
            );
          }
        });
      }
    });
    final state = ref.watch(chatRequestsProvider);
    final controller = ref.read(chatRequestsProvider.notifier);
    final items = state.incoming?.items;
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF03060A)
          : context.tobyColors.pageBackground,
      appBar: AppBar(
        title: const Text('Chat Requests'),
        actions: [
          IconButton(
            tooltip: 'Refresh requests',
            onPressed: state.loading ? null : controller.refreshIncoming,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: controller.refreshIncoming,
          child: ListView(
            padding: const EdgeInsets.all(20),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (state.loading) const LinearProgressIndicator(),
              if (state.error != null) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'We couldn’t load your chat requests. Check your connection and retry.',
                  ),
                ),
                TextButton(
                  onPressed: controller.refreshIncoming,
                  child: const Text('Retry'),
                ),
              ],
              if (state.loading && items == null) const _RequestLoadingRows(),
              if (items != null && items.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'No pending chat requests.',
                    textAlign: TextAlign.center,
                  ),
                ),
              for (final item in items ?? <IncomingChatRequest>[])
                Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: _RequestCard(
                      key: ValueKey(item.requestId),
                      item: item,
                      view: state.relationships[item.publicProfileId],
                      onAction: (action) => controller.mutate(
                        item.publicProfileId,
                        action,
                        requestId: item.requestId,
                      ),
                    ),
                  ),
                ),
              if (state.loadingMore)
                const Center(child: CircularProgressIndicator()),
              if (state.incoming?.nextCursor != null)
                TextButton(
                  onPressed: state.loadingMore || state.loading
                      ? null
                      : controller.loadMore,
                  child: const Text('Load more'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    super.key,
    required this.item,
    required this.view,
    required this.onAction,
  });
  final IncomingChatRequest item;
  final RelationshipView? view;
  final void Function(ChatRequestAction) onAction;
  @override
  Widget build(BuildContext context) {
    void openProfile() => Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            PublicProfileScreen(publicProfileId: item.publicProfileId),
      ),
    );
    return Semantics(
      container: true,
      label: '${item.displayName} wants to connect',
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: context.tobyColors.subtleBorder.withValues(alpha: 0.46),
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: InkWell(
                  onTap: openProfile,
                  child: Semantics(
                    button: true,
                    label: 'Open ${item.displayName} profile',
                    child: ProfileAvatar(
                      name: item.displayName,
                      avatarRef: item.avatarRef,
                      size: 48,
                      showBorder: false,
                    ),
                  ),
                ),
                title: InkWell(
                  onTap: openProfile,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(item.displayName),
                  ),
                ),
              ),
              if (view?.pending == true) const LinearProgressIndicator(),
              if (view?.error != null) Text(view!.error!),
              Wrap(
                spacing: 12,
                children: [
                  OutlinedButton(
                    onPressed: view?.pending == true
                        ? null
                        : () => onAction(ChatRequestAction.accept),
                    child: const Text('Accept'),
                  ),
                  TextButton(
                    onPressed: view?.pending == true
                        ? null
                        : () => onAction(ChatRequestAction.decline),
                    child: const Text('Decline'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RequestLoadingRows extends StatelessWidget {
  const _RequestLoadingRows();

  @override
  Widget build(BuildContext context) => Column(
    children: List.generate(
      4,
      (index) => Container(
        height: 96,
        margin: EdgeInsets.only(bottom: index == 3 ? 0 : 1),
        decoration: BoxDecoration(
          color: context.tobyColors.layeredSurface,
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    ),
  );
}
