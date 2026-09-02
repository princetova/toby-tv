import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../auth/domain/auth_models.dart';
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

class _PublicProfileContent extends StatelessWidget {
  const _PublicProfileContent({required this.profile});

  final PublicProfile profile;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: const ValueKey('public-profile-loaded'),
    padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          children: [
            const SizedBox(height: AppSpacing.large),
            ProfileAvatar(
              name: profile.displayName,
              avatarRef: profile.avatarRef,
              size: 132,
            ),
            const SizedBox(height: AppSpacing.medium),
            Text(
              profile.displayName,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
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
          ],
        ),
      ),
    ),
  );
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
