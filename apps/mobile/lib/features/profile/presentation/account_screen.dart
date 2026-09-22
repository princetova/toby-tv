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
                      _LegalLinks(),
                      if (onDeleteAccount != null) ...[
                        const SizedBox(height: AppSpacing.extraLarge),
                        _DeleteAccountSection(
                          onDeleteAccount: onDeleteAccount!,
                        ),
                      ],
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

class _LegalLinks extends StatelessWidget {
  @override
  Widget build(BuildContext context) => _AccountCard(
    children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Privacy Policy'),
        trailing: const Icon(Icons.open_in_new_rounded),
        onTap: () => unawaited(openTobyLegalUrl(TobyLegalUrls.privacy)),
      ),
      Divider(color: context.tobyColors.subtleBorder),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Terms of Use'),
        trailing: const Icon(Icons.open_in_new_rounded),
        onTap: () => unawaited(openTobyLegalUrl(TobyLegalUrls.terms)),
      ),
      Divider(color: context.tobyColors.subtleBorder),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Account deletion information'),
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
    padding: const EdgeInsets.all(AppSpacing.medium),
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
        Text(
          'Delete Account',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: Theme.of(context).colorScheme.error,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.small),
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

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: context.tobyColors.layeredSurface,
    borderRadius: BorderRadius.circular(AppRadius.large),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.medium),
      child: Column(children: children),
    ),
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
