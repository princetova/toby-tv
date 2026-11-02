import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../auth/domain/auth_models.dart';
import '../../discovery/application/discovery_controller.dart';
import '../../profile/application/viewing_profile_controller.dart';
import '../../profile/application/profile_artwork_snapshot_store.dart';
import '../../profile/presentation/profile_app_shell.dart';
import '../../profile/presentation/profile_entry_screen.dart';

class FoundationScreen extends ConsumerStatefulWidget {
  const FoundationScreen({
    required this.user,
    required this.onSignOut,
    super.key,
  });

  final AuthUser user;
  final VoidCallback onSignOut;

  @override
  ConsumerState<FoundationScreen> createState() => _FoundationScreenState();
}

class _FoundationScreenState extends ConsumerState<FoundationScreen> {
  var _selected = false;

  @override
  void didUpdateWidget(covariant FoundationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user.id != widget.user.id) {
      // Never carry a previous account's profile selection into a new owner.
      _selected = false;
    }
  }

  @override
  void initState() {
    super.initState();
    // Load the durable poster snapshot while the profile/session state is
    // resolving. It is intentionally not awaited and never blocks splash or
    // authentication, but makes returning Profile Entry launches immediate.
    unawaited(ref.read(profileArtworkSnapshotProvider.future));
    // Warm the independent Home cache in the background. This neither drives
    // Profile Entry artwork nor delays selection; it simply lets the direct
    // shell handoff reuse one already-active Home request.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(homeDiscoveryProvider.notifier).refreshQuietly());
    });
  }

  void _selectProfile() {
    if (_selected) return;

    // Profile Entry has its own narrow movie-artwork contract. Home retains
    // its already-warmed cache through the direct shell handoff.
    ref.invalidate(myListControllerProvider);
    ref.invalidate(myListMembershipProvider);

    // The active ViewingProfile is already resolved at this point. Move
    // straight to the shell; Home's durable cache can render independently
    // instead of being hidden behind a fabricated profile-loading page.
    setState(() => _selected = true);
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(viewingProfileControllerProvider);
    return profile.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => _ProfileFailure(
        onRetry: () =>
            ref.read(viewingProfileControllerProvider.notifier).retry(),
        onSignOut: widget.onSignOut,
      ),
      data: (value) {
        final reducedMotion = MediaQuery.disableAnimationsOf(context);
        final child = !_selected
            ? ProfileEntryScreen(
                key: const ValueKey('profile-entry-transition'),
                profile: value,
                onSelected: _selectProfile,
              )
            : ProfileAppShell(
                key: const ValueKey('profile-app-shell-transition'),
                user: widget.user,
                profile: value,
                onSignOut: widget.onSignOut,
              );
        return AnimatedSwitcher(
          duration: reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 150),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.985, end: 1).animate(animation),
              child: child,
            ),
          ),
          child: child,
        );
      },
    );
  }
}

class _ProfileFailure extends StatelessWidget {
  const _ProfileFailure({required this.onRetry, required this.onSignOut});

  final Future<void> Function() onRetry;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.large),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.cloud_off_rounded,
                    size: 64,
                    color: context.tobyColors.secondaryText,
                  ),
                  const SizedBox(height: AppSpacing.large),
                  Text(
                    'We couldn’t load your profile',
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.small),
                  Text(
                    'Check your connection and try again.',
                    style: TextStyle(color: context.tobyColors.secondaryText),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.large),
                  TobyPrimaryButton(
                    label: 'Retry',
                    fullWidth: true,
                    onPressed: () => onRetry(),
                  ),
                  const SizedBox(height: AppSpacing.small),
                  TextButton(
                    onPressed: onSignOut,
                    child: const Text('Sign Out'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
