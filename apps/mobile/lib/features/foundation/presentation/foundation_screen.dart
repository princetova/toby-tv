import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../auth/domain/auth_models.dart';
import '../../profile/application/viewing_profile_controller.dart';
import '../../profile/presentation/profile_app_shell.dart';
import '../../profile/presentation/profile_entry_screen.dart';
import '../../profile/presentation/profile_loading_screen.dart';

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
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (mounted) {
      setState(() {
        _selected = true;
        _transitioning = false;
      });
    }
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
      ),
      data: (value) {
        if (_transitioning) return ProfileLoadingScreen(profile: value);
        if (!_selected) {
          return ProfileEntryScreen(profile: value, onSelected: _selectProfile);
        }
        return ProfileAppShell(
          user: widget.user,
          profile: value,
          onSignOut: widget.onSignOut,
        );
      },
    );
  }
}

class _ProfileFailure extends StatelessWidget {
  const _ProfileFailure({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.large),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.cloud_off_rounded,
                    size: 64,
                    color: AppColors.muted,
                  ),
                  const SizedBox(height: AppSpacing.large),
                  Text(
                    'We couldn’t load your profile',
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.small),
                  const Text(
                    'Check your connection and try again.',
                    style: TextStyle(color: AppColors.muted),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.large),
                  TobyPrimaryButton(
                    label: 'Retry',
                    fullWidth: true,
                    onPressed: () => onRetry(),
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
