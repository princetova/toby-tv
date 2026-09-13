import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../auth/domain/auth_models.dart';
import '../../discovery/application/discovery_controller.dart';
import '../../profile/application/viewing_profile_controller.dart';
import '../../profile/presentation/profile_app_shell.dart';
import '../../profile/presentation/profile_entry_screen.dart';
import '../../profile/presentation/profile_loading_screen.dart';

const profileSelectionTransitionDuration = Duration(milliseconds: 280);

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
  var _transitioning = false;

  Future<void> _selectProfile() async {
    if (_transitioning) return;
    setState(() => _transitioning = true);

    // Clear every owner-scoped discovery view before starting the next Home
    // generation. Home can load behind the short profile transition, while My
    // List remains lazy until its destination is actually opened.
    ref.invalidate(homeDiscoveryProvider);
    ref.invalidate(myListControllerProvider);
    ref.invalidate(myListMembershipProvider);
    unawaited(
      ref
          .read(homeDiscoveryProvider.future)
          .then<void>((_) {}, onError: (_, _) {}),
    );

    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (!reducedMotion) {
      await Future<void>.delayed(profileSelectionTransitionDuration);
    }
    if (!mounted) return;
    setState(() {
      _selected = true;
      _transitioning = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(viewingProfileControllerProvider);
    return profile.when(
      loading: () =>
          const ProfileLoadingScreen(message: 'Preparing your profile'),
      error: (error, _) => _ProfileFailure(
        onRetry: () =>
            ref.read(viewingProfileControllerProvider.notifier).retry(),
        onSignOut: widget.onSignOut,
      ),
      data: (value) {
        final reducedMotion = MediaQuery.disableAnimationsOf(context);
        final child = _transitioning
            ? ProfileLoadingScreen(
                key: const ValueKey('profile-loading-transition'),
                profile: value,
              )
            : !_selected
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
              : profileSelectionTransitionDuration,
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
