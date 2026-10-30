import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/components/surfaces/toby_presentation.dart';
import '../../../design_system/tokens/app_radius.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../auth/domain/auth_models.dart';
import '../../legal/legal_urls.dart';
import '../domain/viewing_profile.dart';
import 'widgets/profile_avatar.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({
    required this.user,
    required this.profile,
    required this.onSignOut,
    this.onDeleteAccount,
    super.key,
  });

  final AuthUser user;
  final ViewingProfile profile;
  final VoidCallback onSignOut;
  final Future<void> Function()? onDeleteAccount;

  @override
  Widget build(BuildContext context) {
    return TobyPresentation(
      builder: (context) {
        return Scaffold(
          key: const ValueKey('account-theme-surface'),
          backgroundColor: context.tobyColors.pageBackground,
          appBar: AppBar(title: const Text('Account')),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 820;
                final horizontal = wide
                    ? AppSpacing.desktopHorizontal
                    : AppSpacing.screenHorizontal;
                final identity = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _AccountHero(user: user, profile: profile),
                    const SizedBox(height: AppSpacing.medium),
                    _AccountSection(
                      key: const ValueKey('account-identity-section'),
                      icon: Icons.badge_outlined,
                      title: 'Identity & access',
                      description: 'The details connected to this account.',
                      children: [
                        _AccountRow(
                          icon: Icons.person_outline_rounded,
                          label: 'Account name',
                          value: user.displayName,
                        ),
                        _AccountRow(
                          icon: Icons.mail_outline_rounded,
                          label: 'Email address',
                          value: user.email,
                        ),
                        _AccountRow(
                          icon: Icons.face_outlined,
                          label: 'Viewing profile',
                          value: profile.name,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.medium),
                    _SecurityNotice(),
                  ],
                );
                final controls = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _LegalLinks(),
                    const SizedBox(height: AppSpacing.medium),
                    _SessionSection(onSignOut: onSignOut),
                    if (onDeleteAccount != null) ...[
                      const SizedBox(height: AppSpacing.medium),
                      _DeleteAccountSection(onDeleteAccount: onDeleteAccount!),
                    ],
                  ],
                );
                return SingleChildScrollView(
                  key: const ValueKey('account-scroll'),
                  padding: EdgeInsets.fromLTRB(
                    horizontal,
                    AppSpacing.medium,
                    horizontal,
                    AppSpacing.extraLarge,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1080),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const TobySectionIntro(
                            eyebrow: 'Account centre',
                            title: 'Your TOBY TV account',
                            description:
                                'Review your identity, session and account controls in one place.',
                          ),
                          if (wide)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(flex: 6, child: identity),
                                const SizedBox(width: AppSpacing.large),
                                Expanded(flex: 5, child: controls),
                              ],
                            )
                          else ...[
                            identity,
                            const SizedBox(height: AppSpacing.medium),
                            controls,
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _LegalLinks extends StatelessWidget {
  @override
  Widget build(BuildContext context) => _AccountSection(
    key: const ValueKey('account-legal-section'),
    icon: Icons.policy_outlined,
    title: 'Privacy & legal',
    description: 'Understand how TOBY TV handles your account.',
    children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Privacy Policy'),
        subtitle: const Text('How your information is handled'),
        trailing: const Icon(Icons.open_in_new_rounded),
        onTap: () => unawaited(openTobyLegalUrl(TobyLegalUrls.privacy)),
      ),
      Divider(color: context.tobyColors.subtleBorder),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Terms of Use'),
        subtitle: const Text('Rules for using TOBY TV'),
        trailing: const Icon(Icons.open_in_new_rounded),
        onTap: () => unawaited(openTobyLegalUrl(TobyLegalUrls.terms)),
      ),
      Divider(color: context.tobyColors.subtleBorder),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Account deletion information'),
        subtitle: const Text('What is removed when an account is deleted'),
        trailing: const Icon(Icons.open_in_new_rounded),
        onTap: () => unawaited(openTobyLegalUrl(TobyLegalUrls.accountDeletion)),
      ),
    ],
  );
}

class _DeleteAccountSection extends StatefulWidget {
  const _DeleteAccountSection({required this.onDeleteAccount});

  final Future<void> Function() onDeleteAccount;

  @override
  State<_DeleteAccountSection> createState() => _DeleteAccountSectionState();
}

class _DeleteAccountSectionState extends State<_DeleteAccountSection> {
  var _deleting = false;

  Future<void> _confirmAndDelete() async {
    if (_deleting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const _DeleteAccountDialog(),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deleting = true);
    try {
      await widget.onDeleteAccount();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is AuthApiException
                ? error.message
                : 'Account deletion could not be completed. Try again.',
          ),
        ),
      );
      setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('account-danger-zone'),
    padding: const EdgeInsets.all(AppSpacing.large),
    decoration: BoxDecoration(
      color: context.tobyColors.layeredSurface,
      borderRadius: BorderRadius.circular(AppRadius.large),
      border: Border.all(
        color: Theme.of(context).colorScheme.error.withValues(alpha: 0.45),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.error.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadius.medium),
              ),
              child: Icon(
                Icons.delete_forever_outlined,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
            const SizedBox(width: AppSpacing.compact),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Danger zone',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Permanent account actions',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: context.tobyColors.subduedText,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.medium),
        Text(
          'Permanently delete this ordinary viewer account and its associated personal data.',
          style: TextStyle(color: context.tobyColors.subduedText),
        ),
        const SizedBox(height: AppSpacing.medium),
        OutlinedButton(
          key: const ValueKey('delete-account'),
          onPressed: _deleting ? null : _confirmAndDelete,
          style: OutlinedButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
            side: BorderSide(color: Theme.of(context).colorScheme.error),
          ),
          child: Text(_deleting ? 'Deleting account…' : 'Delete Account'),
        ),
      ],
    ),
  );
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Delete Account?'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'This permanently removes or anonymizes your profile, viewing activity, lists, messages, reviews, and uploaded viewer media. This cannot be undone.',
          ),
          const SizedBox(height: AppSpacing.medium),
          const Text('Type DELETE to confirm.'),
          const SizedBox(height: AppSpacing.small),
          TextField(
            key: const ValueKey('delete-account-confirmation'),
            controller: _controller,
            autofocus: true,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('confirm-delete-account'),
        onPressed: _controller.text.trim() == 'DELETE'
            ? () => Navigator.of(context).pop(true)
            : null,
        style: FilledButton.styleFrom(
          backgroundColor: Theme.of(context).colorScheme.error,
          foregroundColor: Theme.of(context).colorScheme.onError,
        ),
        child: const Text('Delete permanently'),
      ),
    ],
  );
}

class _AccountHero extends StatelessWidget {
  const _AccountHero({required this.user, required this.profile});

  final AuthUser user;
  final ViewingProfile profile;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('account-hero'),
    padding: const EdgeInsets.all(AppSpacing.large),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Theme.of(context).colorScheme.primary.withValues(alpha: 0.24),
          context.tobyColors.layeredSurface,
        ],
      ),
      borderRadius: BorderRadius.circular(AppRadius.hero),
      border: Border.all(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.24),
      ),
    ),
    child: Row(
      children: [
        ProfileAvatar(
          identityKey: profile.id,
          name: profile.name,
          avatarRef: profile.avatarKey,
          size: 84,
          showBorder: false,
        ),
        const SizedBox(width: AppSpacing.medium),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                profile.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: AppSpacing.extraSmall),
              Text(
                'Signed in as ${user.displayName}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: context.tobyColors.secondaryText,
                ),
              ),
              const SizedBox(height: AppSpacing.small),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.compact,
                  vertical: AppSpacing.extraSmall,
                ),
                decoration: BoxDecoration(
                  color: context.tobyColors.infoSurface,
                  borderRadius: BorderRadius.circular(AppRadius.small),
                ),
                child: const Text('Viewer account'),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _AccountSection extends StatelessWidget {
  const _AccountSection({
    required this.icon,
    required this.title,
    required this.description,
    required this.children,
    super.key,
  });

  final IconData icon;
  final String title;
  final String description;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: context.tobyColors.layeredSurface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.large),
      side: BorderSide(color: context.tobyColors.subtleBorder),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.large),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Theme.of(
                    context,
                  ).colorScheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.medium),
                ),
                child: Icon(icon, color: Theme.of(context).colorScheme.primary),
              ),
              const SizedBox(width: AppSpacing.compact),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleLarge),
                    Text(
                      description,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.tobyColors.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.medium),
          ...children,
        ],
      ),
    ),
  );
}

class _SecurityNotice extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Material(
    color: context.tobyColors.layeredSurface,
    borderRadius: BorderRadius.circular(AppRadius.large),
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.medium),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.verified_user_outlined,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: AppSpacing.compact),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Protected sign-in',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: AppSpacing.extraSmall),
                Text(
                  'Password, verification and session security are managed securely by Firebase Authentication.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.tobyColors.secondaryText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _SessionSection extends StatelessWidget {
  const _SessionSection({required this.onSignOut});

  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) => _AccountSection(
    key: const ValueKey('account-session-section'),
    icon: Icons.devices_outlined,
    title: 'Current session',
    description: 'Control access on this device.',
    children: [
      Text(
        'Signing out removes this account and its selected profile from this device. Your TOBY TV account remains active.',
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: context.tobyColors.subduedText),
      ),
      const SizedBox(height: AppSpacing.medium),
      TobyPrimaryButton(
        label: 'Sign Out',
        fullWidth: true,
        onPressed: onSignOut,
      ),
    ],
  );
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.compact),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: context.tobyColors.secondaryText),
        const SizedBox(width: AppSpacing.compact),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: context.tobyColors.subduedText,
                ),
              ),
              const SizedBox(height: 2),
              Text(value),
            ],
          ),
        ),
      ],
    ),
  );
}
