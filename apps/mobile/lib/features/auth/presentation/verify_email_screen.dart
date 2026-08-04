import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../application/auth_controller.dart';
import 'auth_validators.dart';
import 'widgets/auth_error_banner.dart';
import 'widgets/auth_help_disclosure.dart';
import 'widgets/auth_identity_row.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/verification_code_field.dart';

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
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  var _isVerifying = false;
  var _isResending = false;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_isVerifying || _isResending) {
      return;
    }
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() => _isVerifying = true);
    try {
      final success = await ref
          .read(authControllerProvider.notifier)
          .verifyEmail(email: widget.email, code: _codeController.text);
      if (success && mounted) {
        widget.onVerified();
      }
    } finally {
      if (mounted) {
        setState(() => _isVerifying = false);
      }
    }
  }

  Future<void> _resend() async {
    if (_isVerifying || _isResending) {
      return;
    }
    setState(() => _isResending = true);
    try {
      final success = await ref
          .read(authControllerProvider.notifier)
          .resendVerification(widget.email);
      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('A new verification code was sent.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isResending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final isBusy = _isVerifying || _isResending;
    return AuthScaffold(
      title: 'Enter the code we sent to your email',
      subtitle: '',
      onBack: widget.onChangeEmail,
      layout: AuthScaffoldLayout.plain,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (auth.hasError) ...[
              AuthErrorBanner(error: auth.error!),
              const SizedBox(height: AppSpacing.medium),
            ],
            AuthIdentityRow(
              email: widget.email,
              onChange: widget.onChangeEmail,
              enabled: !isBusy,
            ),
            const SizedBox(height: AppSpacing.large),
            VerificationCodeField(
              key: const ValueKey('verify-email-code'),
              controller: _codeController,
              validator: AuthValidators.verificationCode,
              autofocus: true,
              enabled: !isBusy,
              onFieldSubmitted: (_) => _verify(),
            ),
            const SizedBox(height: AppSpacing.small),
            const Text(
              'This code will expire in 15 minutes.',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 13,
                height: 1.35,
              ),
            ),
            const SizedBox(height: AppSpacing.medium),
            TobyPrimaryButton(
              label: 'Verify email',
              fullWidth: true,
              isLoading: _isVerifying,
              isEnabled: !_isResending,
              treatment: TobyPrimaryButtonTreatment.flat,
              onPressed: _verify,
            ),
            const SizedBox(height: AppSpacing.small),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'Didn’t get a code?',
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                TextButton(
                  onPressed: isBusy ? null : _resend,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    disabledForegroundColor: AppColors.muted,
                  ),
                  child: _isResending
                      ? const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            ),
                            SizedBox(width: AppSpacing.small),
                            Text('Resending…'),
                          ],
                        )
                      : const Text(
                          'Resend code',
                          style: TextStyle(
                            decoration: TextDecoration.underline,
                            decorationColor: Colors.white,
                          ),
                        ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.medium),
            const AuthHelpDisclosure(
              message: 'Check your inbox and spam folder, or resend the code.',
            ),
          ],
        ),
      ),
    );
  }
}
