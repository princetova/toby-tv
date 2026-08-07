import 'package:flutter/material.dart';

import '../../../design_system/components/branding/toby_wordmark.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../domain/viewing_profile.dart';
import 'widgets/profile_avatar.dart';

class ProfileEntryScreen extends StatelessWidget {
  const ProfileEntryScreen({
    required this.profile,
    required this.onSelected,
    super.key,
  });

  final ViewingProfile profile;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.screenHorizontal,
              vertical: AppSpacing.large,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - AppSpacing.large * 2,
              ),
              child: Column(
                children: [
                  const Align(
                    alignment: Alignment.center,
                    child: TobyWordmark(width: 112),
                  ),
                  SizedBox(
                    height: constraints.maxHeight < 650
                        ? 52
                        : constraints.maxHeight * .22,
                  ),
                  Text(
                    'Who’s watching?',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.extraLarge),
                  Semantics(
                    button: true,
                    label: 'Continue as ${profile.name}',
                    child: InkWell(
                      key: const ValueKey('profile-entry-tile'),
                      borderRadius: BorderRadius.circular(24),
                      onTap: onSelected,
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.medium),
                        child: Column(
                          children: [
                            ProfileAvatar(name: profile.name, size: 142),
                            const SizedBox(height: AppSpacing.medium),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 240),
                              child: Text(
                                profile.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(
                                      color: AppColors.onSurface,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: constraints.maxHeight < 650 ? 28 : 100),
                  Text(
                    'One account. One personal viewing profile.',
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: AppColors.muted),
                    textAlign: TextAlign.center,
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
