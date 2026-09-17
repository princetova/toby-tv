import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/components/surfaces/toby_presentation.dart';
import '../../../design_system/tokens/app_radius.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../auth/domain/auth_models.dart';
import '../domain/viewing_profile.dart';
import 'widgets/profile_avatar.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({
    required this.user,
    required this.profile,
    required this.onSignOut,
    super.key,
  });

  final AuthUser user;
  final ViewingProfile profile;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return TobyPresentation(
      builder: (context) {
        return Scaffold(
          key: const ValueKey('account-theme-surface'),
          backgroundColor: context.tobyColors.pageBackground,
          appBar: AppBar(title: const Text('Account')),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const TobySectionIntro(
                        eyebrow: 'Account',
                        title: 'Your TOBY TV',
                        description:
                            'Your identity, account details and session.',
                      ),
                      Center(
                        child: ProfileAvatar(
                          identityKey: profile.id,
                          name: profile.name,
                          avatarRef: profile.avatarKey,
                          size: 112,
                          showBorder: false,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.large),
                      _AccountCard(
                        children: [
                          _AccountRow(
                            label: 'Account name',
                            value: user.displayName,
                          ),
                          Divider(color: context.tobyColors.subtleBorder),
                          _AccountRow(label: 'Email', value: user.email),
                          Divider(color: context.tobyColors.subtleBorder),
                          _AccountRow(
                            label: 'Viewing profile',
                            value: profile.name,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.medium),
                      Text(
                        'Your password, verification and session security are managed by Firebase Authentication.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: context.tobyColors.subduedText,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.extraLarge),
                      TobyPrimaryButton(
                        label: 'Sign Out',
                        fullWidth: true,
                        onPressed: onSignOut,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.medium),
    decoration: BoxDecoration(
      color: context.tobyColors.layeredSurface,
      borderRadius: BorderRadius.circular(AppRadius.large),
    ),
    child: Column(children: children),
  );
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.small),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: context.tobyColors.subduedText),
          ),
        ),
        const SizedBox(width: AppSpacing.medium),
        Expanded(
          flex: 2,
          child: Text(
            value,
            textAlign: TextAlign.end,
            overflow: TextOverflow.ellipsis,
            maxLines: 2,
          ),
        ),
      ],
    ),
  );
}
