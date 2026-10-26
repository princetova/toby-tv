import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../application/auth_controller.dart';
import 'auth_validators.dart';
import 'widgets/auth_error_banner.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/auth_text_field.dart';

class PasswordRecoveryFlow extends ConsumerStatefulWidget {
  const PasswordRecoveryFlow({required this.onBackToSignIn, super.key});

  final VoidCallback onBackToSignIn;

  @override
  ConsumerState<PasswordRecoveryFlow> createState() =>
      _PasswordRecoveryFlowState();
}

class _PasswordRecoveryFlowState extends ConsumerState<PasswordRecoveryFlow> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  var _loading = false;
  var _sent = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _sendResetEmail() async {
    if (_loading) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _loading = true);
    try {
      final sent = await ref
          .read(authControllerProvider.notifier)
          .sendPasswordResetEmail(_emailController.text);
      if (sent && mounted) setState(() => _sent = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    if (_sent) {
      return AuthScaffold(
        title: 'Check your email',
        subtitle: 'Use the secure Firebase link to choose a new password.',
        onBack: widget.onBackToSignIn,
        layout: AuthScaffoldLayout.plain,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.mark_email_read_outlined,
              color: AppColors.brandBlue,
              size: 64,
              semanticLabel: 'Password reset email sent',
            ),
            const SizedBox(height: AppSpacing.large),
            Text(
              'If an account exists for that address, Firebase has sent password-reset instructions.',
              style: TextStyle(
                color: context.tobyColors.primaryText,
                fontSize: 16,
                height: 1.45,
              ),
            ),
            const SizedBox(height: AppSpacing.large),
            TobyPrimaryButton(
              label: 'Back to sign in',
              fullWidth: true,
              treatment: TobyPrimaryButtonTreatment.flat,
              onPressed: widget.onBackToSignIn,
            ),
          ],
        ),
      );
    }

    return AuthScaffold(
      title: 'Forgot your password?',
      subtitle: 'Enter your email address to continue.',
      onBack: widget.onBackToSignIn,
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
            AuthTextField(
              key: const ValueKey('recovery-email'),
              controller: _emailController,
              label: 'Email address',
              enabled: !_loading,
              validator: AuthValidators.email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              onFieldSubmitted: (_) => _sendResetEmail(),
            ),
            const SizedBox(height: AppSpacing.medium),
            TobyPrimaryButton(
              label: _loading ? 'Sending reset email…' : 'Send reset email',
              fullWidth: true,
              treatment: TobyPrimaryButtonTreatment.flat,
              isLoading: _loading,
              onPressed: _sendResetEmail,
            ),
          ],
        ),
      ),
    );
  }
}
