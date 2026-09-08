import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../domain/viewing_profile.dart';
import 'widgets/profile_avatar.dart';

class ProfileLoadingScreen extends StatefulWidget {
  const ProfileLoadingScreen({
    this.profile,
    this.message = 'Loading your profile',
    super.key,
  });

  final ViewingProfile? profile;
  final String message;

  @override
  State<ProfileLoadingScreen> createState() => _ProfileLoadingScreenState();
}

class _ProfileLoadingScreenState extends State<ProfileLoadingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  var _motionConfigured = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 720),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_motionConfigured) return;
    _motionConfigured = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      backgroundColor: context.tobyColors.pageBackground,
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 0.68,
            colors: [
              Color.alphaBlend(
                Theme.of(context).colorScheme.primary.withValues(alpha: 0.16),
                context.tobyColors.pageBackground,
              ),
              context.tobyColors.pageBackground,
              context.tobyColors.pageBackground,
            ],
            stops: const [0, 0.58, 1],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: Semantics(
              label: widget.message,
              liveRegion: true,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  final pulse = reducedMotion
                      ? 1.0
                      : 0.97 + (_controller.value * 0.03);
                  return Transform.scale(
                    scale: pulse,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.profile == null)
                          SizedBox(
                            width: 220,
                            height: 138,
                            child: Image.asset(
                              'assets/branding/toby_tv_monogram.png',
                              key: const ValueKey('profile-loading-monogram'),
                              fit: BoxFit.contain,
                              semanticLabel: 'TOBY TV',
                              errorBuilder: (context, error, stackTrace) =>
                                  const Center(
                                    child: Icon(
                                      Icons.person_outline_rounded,
                                      size: 64,
                                      semanticLabel: 'Loading profile',
                                    ),
                                  ),
                            ),
                          )
                        else
                          ProfileAvatar(
                            identityKey: widget.profile!.id,
                            name: widget.profile!.name,
                            avatarRef: widget.profile!.avatarKey,
                            size: 138,
                          ),
                        const SizedBox(height: AppSpacing.extraLarge),
                        Container(
                          width: 62,
                          height: 62,
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: context.tobyColors.selectedSurface,
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.brandBlue.withValues(
                                  alpha: 0.38,
                                ),
                                blurRadius: 24,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: CircularProgressIndicator(
                            value: reducedMotion ? 0.74 : null,
                            color: Theme.of(context).colorScheme.primary,
                            backgroundColor: context.tobyColors.outline,
                            strokeWidth: 5,
                            semanticsLabel: 'Loading profile',
                          ),
                        ),
                        const SizedBox(height: AppSpacing.medium),
                        Text(
                          widget.message,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: context.tobyColors.secondaryText,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
