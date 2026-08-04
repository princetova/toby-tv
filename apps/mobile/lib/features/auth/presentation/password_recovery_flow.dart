import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../domain/auth_password.dart';
import 'auth_validators.dart';
import 'password_recovery_service.dart';
import 'widgets/auth_identity_row.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/auth_text_field.dart';
import 'widgets/verification_code_field.dart';

enum PasswordRecoveryStage { email, code, newPassword, changed }

class PasswordRecoveryFlow extends StatefulWidget {
  const PasswordRecoveryFlow({
    required this.onBackToSignIn,
    this.service,
    this.initialStage = PasswordRecoveryStage.email,
    this.previewEmail = '',
    this.previewCode = '',
    super.key,
  });

  final VoidCallback onBackToSignIn;
  final PasswordRecoveryService? service;
  final PasswordRecoveryStage initialStage;
  final String previewEmail;
  final String previewCode;

  @override
  State<PasswordRecoveryFlow> createState() => _PasswordRecoveryFlowState();
}

class _PasswordRecoveryFlowState extends State<PasswordRecoveryFlow> {
  late PasswordRecoveryStage _stage = widget.initialStage;
  late String _email = widget.previewEmail;
  late String _code = widget.previewCode;

  @override
  Widget build(BuildContext context) {
    return switch (_stage) {
      PasswordRecoveryStage.email => ForgotPasswordScreen(
        onBack: widget.onBackToSignIn,
        onRequestCode: widget.service?.requestCode,
        onCodeRequested: (email) => setState(() {
          _email = email;
          _stage = PasswordRecoveryStage.code;
        }),
      ),
      PasswordRecoveryStage.code => RecoveryCodeScreen(
        email: _email,
        onBack: () => setState(() => _stage = PasswordRecoveryStage.email),
        onChangeEmail: () =>
            setState(() => _stage = PasswordRecoveryStage.email),
        onVerifyCode: widget.service == null
            ? null
            : (code) => widget.service!.verifyCode(email: _email, code: code),
        onResend: widget.service == null
            ? null
            : () => widget.service!.resendCode(_email),
        onVerified: (code) => setState(() {
          _code = code;
          _stage = PasswordRecoveryStage.newPassword;
        }),
      ),
      PasswordRecoveryStage.newPassword => CreateNewPasswordScreen(
        onBack: () => setState(() => _stage = PasswordRecoveryStage.code),
        onResetPassword: widget.service == null
            ? null
            : (password) => widget.service!.resetPassword(
                email: _email,
                code: _code,
                password: password,
              ),
        onPasswordChanged: () =>
            setState(() => _stage = PasswordRecoveryStage.changed),
      ),
      PasswordRecoveryStage.changed => PasswordChangedScreen(
        onBackToSignIn: widget.onBackToSignIn,
      ),
    };
  }
}

String _recoveryError(Object error) =>
    error is PasswordRecoveryPresentationException
    ? error.message
    : 'Something went wrong. Please try again.';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({
    required this.onBack,
    required this.onCodeRequested,
    this.onRequestCode,
    super.key,
  });

  final VoidCallback onBack;
  final Future<void> Function(String email)? onRequestCode;
  final ValueChanged<String> onCodeRequested;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  var _loading = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final request = widget.onRequestCode;
    if (request == null) {
      setState(() => _error = 'Password recovery is not available yet.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final email = _emailController.text.trim().toLowerCase();
    try {
      await request(email);
      if (mounted) widget.onCodeRequested(email);
    } catch (error) {
      if (mounted) setState(() => _error = _recoveryError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Forgot your password?',
      subtitle: 'Enter your email address to continue.',
      onBack: widget.onBack,
      layout: AuthScaffoldLayout.plain,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error case final error?) ...[
              _InlineRecoveryError(error),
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
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: AppSpacing.medium),
            TobyPrimaryButton(
              label: 'Continue',
              fullWidth: true,
              treatment: TobyPrimaryButtonTreatment.flat,
              isLoading: _loading,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class RecoveryCodeScreen extends StatefulWidget {
  const RecoveryCodeScreen({
    required this.email,
    required this.onBack,
    required this.onChangeEmail,
    required this.onVerified,
    this.onVerifyCode,
    this.onResend,
    this.resendCooldown = const Duration(seconds: 30),
    super.key,
  });

  final String email;
  final VoidCallback onBack;
  final VoidCallback onChangeEmail;
  final Future<void> Function(String code)? onVerifyCode;
  final Future<void> Function()? onResend;
  final ValueChanged<String> onVerified;
  final Duration resendCooldown;

  @override
  State<RecoveryCodeScreen> createState() => _RecoveryCodeScreenState();
}

class _RecoveryCodeScreenState extends State<RecoveryCodeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  Timer? _timer;
  var _secondsRemaining = 0;
  var _verifying = false;
  var _resending = false;
  String? _error;

  @override
  void dispose() {
    _timer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_verifying || _resending) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final verify = widget.onVerifyCode;
    if (verify == null) {
      setState(() => _error = 'Password recovery is not available yet.');
      return;
    }
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      await verify(_codeController.text);
      if (mounted) widget.onVerified(_codeController.text);
    } catch (error) {
      if (mounted) setState(() => _error = _recoveryError(error));
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _resend() async {
    if (_secondsRemaining > 0 || _verifying || _resending) return;
    final resend = widget.onResend;
    if (resend == null) {
      setState(() => _error = 'Password recovery is not available yet.');
      return;
    }
    setState(() {
      _resending = true;
      _error = null;
    });
    try {
      await resend();
      if (!mounted) return;
      setState(() => _secondsRemaining = widget.resendCooldown.inSeconds);
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || _secondsRemaining <= 1) {
          timer.cancel();
          if (mounted) setState(() => _secondsRemaining = 0);
        } else {
          setState(() => _secondsRemaining -= 1);
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = _recoveryError(error));
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _verifying || _resending;
    return AuthScaffold(
      title: 'Enter the code we sent to your email',
      subtitle: '',
      onBack: widget.onBack,
      layout: AuthScaffoldLayout.plain,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error case final error?) ...[
              _InlineRecoveryError(error),
              const SizedBox(height: AppSpacing.medium),
            ],
            AuthIdentityRow(
              email: widget.email,
              onChange: widget.onChangeEmail,
              enabled: !busy,
            ),
            const SizedBox(height: AppSpacing.large),
            VerificationCodeField(
              key: const ValueKey('recovery-code'),
              controller: _codeController,
              validator: AuthValidators.verificationCode,
              enabled: !busy,
              autofocus: true,
              onFieldSubmitted: (_) => _verify(),
            ),
            const SizedBox(height: AppSpacing.small),
            const Text(
              'This code will expire in 15 minutes.',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
            const SizedBox(height: AppSpacing.medium),
            TobyPrimaryButton(
              label: 'Continue',
              fullWidth: true,
              treatment: TobyPrimaryButtonTreatment.flat,
              isLoading: _verifying,
              isEnabled: !_resending,
              onPressed: _verify,
            ),
            const SizedBox(height: AppSpacing.small),
            TextButton(
              onPressed: busy || _secondsRemaining > 0 ? null : _resend,
              child: _resending
                  ? const Text('Resending…')
                  : Text(
                      _secondsRemaining > 0
                          ? 'Resend code in ${_secondsRemaining}s'
                          : 'Resend code',
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class CreateNewPasswordScreen extends StatefulWidget {
  const CreateNewPasswordScreen({
    required this.onBack,
    required this.onPasswordChanged,
    this.onResetPassword,
    super.key,
  });

  final VoidCallback onBack;
  final Future<void> Function(String password)? onResetPassword;
  final VoidCallback onPasswordChanged;

  @override
  State<CreateNewPasswordScreen> createState() =>
      _CreateNewPasswordScreenState();
}

class _CreateNewPasswordScreenState extends State<CreateNewPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmationController = TextEditingController();
  var _hidePassword = true;
  var _hideConfirmation = true;
  var _loading = false;
  String? _error;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmationController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final reset = widget.onResetPassword;
    if (reset == null) {
      setState(() => _error = 'Password recovery is not available yet.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await reset(_passwordController.text);
      if (mounted) widget.onPasswordChanged();
    } catch (error) {
      if (mounted) setState(() => _error = _recoveryError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Create a new password',
      subtitle: 'Use 15–128 characters. Spaces and passphrases are welcome.',
      onBack: widget.onBack,
      layout: AuthScaffoldLayout.plain,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error case final error?) ...[
              _InlineRecoveryError(error),
              const SizedBox(height: AppSpacing.medium),
            ],
            AuthTextField(
              key: const ValueKey('recovery-new-password'),
              controller: _passwordController,
              label: 'New password',
              enabled: !_loading,
              validator: AuthValidators.password,
              obscureText: _hidePassword,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              onToggleObscure: () =>
                  setState(() => _hidePassword = !_hidePassword),
            ),
            const SizedBox(height: AppSpacing.medium),
            AuthTextField(
              key: const ValueKey('recovery-confirm-password'),
              controller: _confirmationController,
              label: 'Confirm new password',
              enabled: !_loading,
              validator: (value) {
                final error = AuthValidators.password(value);
                if (error != null) return error;
                return AuthPassword.normalizeNfc(value ?? '') ==
                        AuthPassword.normalizeNfc(_passwordController.text)
                    ? null
                    : 'The passwords do not match.';
              },
              obscureText: _hideConfirmation,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.newPassword],
              onToggleObscure: () =>
                  setState(() => _hideConfirmation = !_hideConfirmation),
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: AppSpacing.medium),
            TobyPrimaryButton(
              label: 'Change password',
              fullWidth: true,
              treatment: TobyPrimaryButtonTreatment.flat,
              isLoading: _loading,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class PasswordChangedScreen extends StatelessWidget {
  const PasswordChangedScreen({required this.onBackToSignIn, super.key});

  final VoidCallback onBackToSignIn;

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Password changed',
      subtitle:
          'Your password has been updated. You can now sign in with your new password.',
      layout: AuthScaffoldLayout.plain,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Align(
            alignment: Alignment.centerLeft,
            child: Icon(
              Icons.check_circle_rounded,
              color: Color(0xFF74D9A6),
              size: 72,
            ),
          ),
          const SizedBox(height: AppSpacing.extraLarge),
          TobyPrimaryButton(
            label: 'Back to sign in',
            fullWidth: true,
            treatment: TobyPrimaryButtonTreatment.flat,
            onPressed: onBackToSignIn,
          ),
        ],
      ),
    );
  }
}

class _InlineRecoveryError extends StatelessWidget {
  const _InlineRecoveryError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey('recovery-error'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.error.withValues(alpha: 0.7)),
        ),
        child: Text(
          message,
          style: const TextStyle(color: AppColors.error, height: 1.35),
        ),
      ),
    );
  }
}
