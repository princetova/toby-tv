import 'package:flutter/material.dart';

import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../domain/viewing_profile.dart';
import 'widgets/profile_avatar.dart';

class ProfileLoadingScreen extends StatelessWidget {
  const ProfileLoadingScreen({
    this.profile,
    this.message = 'Loading your profile',
    super.key,
  });

  final ViewingProfile? profile;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Center(
          child: Semantics(
            label: message,
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ProfileAvatar(
                  name: profile?.name ?? 'TOBY',
                  avatarRef: profile?.avatarKey,
                  size: 138,
                ),
                const SizedBox(height: AppSpacing.extraLarge),
                const SizedBox(
                  width: 54,
                  height: 54,
                  child: CircularProgressIndicator(
                    color: AppColors.brandBlue,
                    strokeWidth: 6,
                    semanticsLabel: 'Loading profile',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
