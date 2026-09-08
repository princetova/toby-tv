import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../auth/domain/auth_models.dart';
import '../../chat_requests/application/chat_request_controller.dart';
import '../../chat_requests/domain/chat_request_models.dart';
import '../../chat_requests/presentation/chat_relationship_actions.dart';
import '../../profile_blocks/application/profile_block_controller.dart';
import '../../profile_blocks/domain/profile_block_models.dart';
import '../application/public_profile_controller.dart';
import '../domain/public_profile.dart';
import 'widgets/profile_avatar.dart';

class PublicProfileScreen extends ConsumerWidget {
  const PublicProfileScreen({required this.publicProfileId, super.key});

  final String publicProfileId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(publicProfileProvider(publicProfileId));
    return Scaffold(
      appBar: AppBar(title: const Text('Viewer Profile')),
      body: SafeArea(
        child: profile.when(
          loading: () => const Center(
            child: CircularProgressIndicator(
              key: ValueKey('public-profile-loading'),
            ),
          ),
          error: (error, _) => _PublicProfileFailure(
            unavailable: error is AuthApiException && error.statusCode == 404,
            onRetry: () => ref
                .read(publicProfileProvider(publicProfileId).notifier)
                .retry(),
          ),
          data: (value) => _PublicProfileContent(profile: value),
        ),
      ),
    );
  }
}

class _PublicProfileContent extends ConsumerWidget {
  const _PublicProfileContent({required this.profile});

  final PublicProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final relationship = ref.watch(
      chatRequestsProvider.select(
        (state) => state.relationships[profile.publicProfileId]?.value?.kind,
      ),
    );
    final blocking = ref.watch(
      profileBlocksProvider.select(
        (state) => state.mutating.contains(profile.publicProfileId),
      ),
    );
    return SingleChildScrollView(
      key: const ValueKey('public-profile-loaded'),
      padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            children: [
              if (!profile.isViewer &&
                  relationship != RelationshipKind.restricted)
                Align(
                  alignment: Alignment.centerRight,
                  child: PopupMenuButton<String>(
                    key: const ValueKey('public-profile-overflow'),
                    tooltip: 'Profile actions',
                    enabled: !blocking,
                    onSelected: (value) {
                      if (value == 'block') {
                        _confirmBlock(context, ref);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'block',
                        child: Text('Block viewer'),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: AppSpacing.large),
              ProfileAvatar(
                identityKey: profile.publicProfileId,
                name: profile.displayName,
                avatarRef: profile.avatarRef,
                size: 132,
              ),
              const SizedBox(height: AppSpacing.medium),
              Text(
                profile.displayName,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (profile.isViewer) ...[
                const SizedBox(height: AppSpacing.small),
                const Chip(
                  key: ValueKey('public-profile-self'),
                  label: Text('This is you'),
                ),
              ],
              if (profile.bio case final bio? when bio.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpacing.medium),
                Text(
                  bio,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: context.tobyColors.secondaryText,
                    height: 1.5,
                  ),
                ),
              ],
              if (!profile.isViewer) ...[
                const SizedBox(height: AppSpacing.medium),
                ChatRelationshipActions(
                  publicProfileId: profile.publicProfileId,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmBlock(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Block viewer?'),
        content: const Text(
          'Existing chat requests and connection access will be removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Block'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final succeeded = await ref
        .read(profileBlocksProvider.notifier)
        .block(
          BlockedProfile(
            publicProfileId: profile.publicProfileId,
            displayName: profile.displayName,
            avatarRef: profile.avatarRef,
          ),
        );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          succeeded
              ? '${profile.displayName} has been blocked.'
              : 'Unable to block viewer. Try again.',
        ),
      ),
    );
  }
}

class _PublicProfileFailure extends StatelessWidget {
  const _PublicProfileFailure({
    required this.unavailable,
    required this.onRetry,
  });

  final bool unavailable;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    key: ValueKey(
      unavailable ? 'public-profile-unavailable' : 'public-profile-error',
    ),
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            unavailable ? Icons.person_off_outlined : Icons.cloud_off_outlined,
            size: 48,
            color: context.tobyColors.secondaryText,
          ),
          const SizedBox(height: AppSpacing.medium),
          Text(
            unavailable
                ? 'This profile is unavailable.'
                : 'This profile could not be loaded.',
            textAlign: TextAlign.center,
          ),
          if (!unavailable) ...[
            const SizedBox(height: AppSpacing.medium),
            OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ],
      ),
    ),
  );
}
