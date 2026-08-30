import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../application/auth_controller.dart';
import 'widgets/auth_error_banner.dart';
import 'widgets/auth_help_disclosure.dart';
import 'widgets/auth_identity_row.dart';
import 'widgets/auth_scaffold.dart';

class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({
    required this.email,
    required this.onVerified,
    required this.onChangeEmail,
    super.key,
  });

  final String email;
  final VoidCallback onVerified;
  final VoidCallback onChangeEmail;

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  var _isChecking = false;
  var _isResending = false;

  Future<void> _checkStatus() async {
    if (_isChecking || _isResending) return;
    setState(() => _isChecking = true);
    try {
      final verified = await ref
          .read(authControllerProvider.notifier)
          .checkEmailVerification();
      if (verified && mounted) {
        widget.onVerified();
      } else if (mounted && !ref.read(authControllerProvider).hasError) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Your email is not verified yet. Open the link and try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isChecking = false);
    }
  }

  Future<void> _resend() async {
    if (_isChecking || _isResending) return;
    setState(() => _isResending = true);
    try {
      final sent = await ref
          .read(authControllerProvider.notifier)
          .resendVerification();
      if (sent && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('A new verification email was sent.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  Future<void> _changeEmail() async {
    if (_isChecking || _isResending) return;
    await ref.read(authControllerProvider.notifier).signOut();
    if (mounted) widget.onChangeEmail();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final isBusy = _isChecking || _isResending;
    return AuthScaffold(
      title: 'Check your email',
      subtitle: '',
      onBack: _changeEmail,
      layout: AuthScaffoldLayout.plain,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (auth.hasError) ...[
            AuthErrorBanner(error: auth.error!),
            const SizedBox(height: AppSpacing.medium),
          ],
          AuthIdentityRow(
            email: widget.email,
            onChange: _changeEmail,
            enabled: !isBusy,
          ),
          const SizedBox(height: AppSpacing.large),
          const Icon(
            Icons.mark_email_read_outlined,
            color: AppColors.brandBlue,
            size: 58,
            semanticLabel: 'Verification email sent',
          ),
          const SizedBox(height: AppSpacing.medium),
          Text(
            'We sent a verification link to your email. Open the link, then return to TOBY TV and check your status.',
            style: TextStyle(
              color: context.tobyColors.primaryText,
              fontSize: 16,
              height: 1.45,
            ),
          ),
          const SizedBox(height: AppSpacing.large),
          TobyPrimaryButton(
            label: "I've verified my email",
            fullWidth: true,
            isLoading: _isChecking,
            isEnabled: !_isResending,
            treatment: TobyPrimaryButtonTreatment.flat,
            onPressed: _checkStatus,
          ),
          const SizedBox(height: AppSpacing.small),
          TextButton(
            onPressed: isBusy ? null : _resend,
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.primary,
              disabledForegroundColor: context.tobyColors.secondaryText,
            ),
            child: _isResending
                ? const Text('Sending...')
                : Text(
                    'Resend verification email',
                    style: TextStyle(
                      decoration: TextDecoration.underline,
                      decorationColor: Theme.of(context).colorScheme.primary,
                    ),
                  ),
          ),
          const SizedBox(height: AppSpacing.medium),
          const AuthHelpDisclosure(
            message: 'Check your inbox and spam folder before resending.',
          ),
        ],
      ),
    );
  }
}
