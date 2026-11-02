import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../profile/presentation/public_profile_screen.dart';
import '../../profile/presentation/widgets/profile_avatar.dart';
import '../application/profile_block_controller.dart';
import '../domain/profile_block_models.dart';

class BlockedViewersScreen extends ConsumerStatefulWidget {
  const BlockedViewersScreen({super.key});

  @override
  ConsumerState<BlockedViewersScreen> createState() =>
      _BlockedViewersScreenState();
}

class _BlockedViewersScreenState extends ConsumerState<BlockedViewersScreen> {
  @override
  void initState() {
    super.initState();
    scheduleMicrotask(() {
      if (mounted) {
        unawaited(ref.read(profileBlocksProvider.notifier).refresh());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(profileBlocksProvider);
    final controller = ref.read(profileBlocksProvider.notifier);
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF03060A)
          : context.tobyColors.pageBackground,
      appBar: AppBar(title: const Text('Blocked Viewers')),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: controller.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            children: [
              if (state.loading) const LinearProgressIndicator(),
              if (state.error != null) ...[
                Text(state.error!),
                TextButton(
                  onPressed: controller.refresh,
                  child: const Text('Retry'),
                ),
              ],
              if (state.loaded && state.items.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'You have not blocked any viewers.',
                    textAlign: TextAlign.center,
                  ),
                ),
              for (final profile in state.items)
                _BlockedViewerTile(
                  key: ValueKey('blocked-${profile.publicProfileId}'),
                  profile: profile,
                  busy: state.mutating.contains(profile.publicProfileId),
                  onUnblock: () async {
                    final succeeded = await controller.unblock(
                      profile.publicProfileId,
                    );
                    if (!context.mounted || succeeded) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Unable to unblock viewer.'),
                      ),
                    );
                  },
                ),
              if (state.loadingMore)
                const Center(child: CircularProgressIndicator()),
              if (state.nextCursor != null)
                TextButton(
                  onPressed: state.loadingMore ? null : controller.loadMore,
                  child: const Text('Load more'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BlockedViewerTile extends StatelessWidget {
  const _BlockedViewerTile({
    super.key,
    required this.profile,
    required this.busy,
    required this.onUnblock,
  });

  final BlockedProfile profile;
  final bool busy;
  final VoidCallback onUnblock;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(
        bottom: BorderSide(
          color: context.tobyColors.subtleBorder.withValues(alpha: 0.46),
        ),
      ),
    ),
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      leading: ProfileAvatar(
        identityKey: profile.publicProfileId,
        name: profile.displayName,
        avatarRef: profile.avatarRef,
        size: 48,
        showBorder: false,
      ),
      title: Text(
        profile.displayName,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      onTap: profile.available
          ? () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => PublicProfileScreen(
                  publicProfileId: profile.publicProfileId,
                ),
              ),
            )
          : null,
      trailing: TextButton(
        onPressed: busy ? null : onUnblock,
        child: const Text('Unblock'),
      ),
    ),
  );
}
