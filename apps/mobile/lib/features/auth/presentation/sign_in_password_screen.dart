import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../application/auth_controller.dart';
import 'widgets/auth_error_banner.dart';
import 'widgets/auth_help_disclosure.dart';
import 'widgets/auth_identity_row.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/auth_text_field.dart';

class SignInPasswordScreen extends ConsumerStatefulWidget {
  const SignInPasswordScreen({
    required this.email,
    required this.onSignedIn,
    required this.onVerificationRequired,
    required this.onAccountSetupRequired,
    required this.onChangeEmail,
    this.onForgotPassword,
    super.key,
  });

  final String email;
  final VoidCallback onSignedIn;
  final ValueChanged<String> onVerificationRequired;
  final ValueChanged<String> onAccountSetupRequired;
  final VoidCallback onChangeEmail;
  final VoidCallback? onForgotPassword;

  @override
  ConsumerState<SignInPasswordScreen> createState() =>
      _SignInPasswordScreenState();
}

class _SignInPasswordScreenState extends ConsumerState<SignInPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  var _hidePassword = true;
  var _submitting = false;
  late final AuthController _authController;
  late int _signInContextId;

  @override
  void initState() {
    super.initState();
    _authController = ref.read(authControllerProvider.notifier);
    _signInContextId = _authController.beginSignInContext(widget.email);
    _passwordController.addListener(_onPasswordChanged);
    scheduleMicrotask(() {
      if (mounted) {
        _authController.activateSignInContext(_signInContextId, widget.email);
      }
    });
  }

  @override
  void didUpdateWidget(covariant SignInPasswordScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.email.trim().toLowerCase() ==
        widget.email.trim().toLowerCase()) {
      return;
    }
    _authController.cancelSignInContext(_signInContextId);
    _signInContextId = _authController.beginSignInContext(widget.email);
    _passwordController.clear();
    scheduleMicrotask(() {
      if (mounted) {
        _authController.activateSignInContext(_signInContextId, widget.email);
      }
    });
  }

  void _onPasswordChanged() {
    _authController.clearCredentialSignInError(_signInContextId);
  }

  @override
  void dispose() {
    _authController.cancelSignInContext(_signInContextId);
    _passwordController
      ..removeListener(_onPasswordChanged)
      ..dispose();
    super.dispose();
  }

  void _changeEmail() {
    _authController.cancelSignInContext(_signInContextId);
    widget.onChangeEmail();
  }

  Future<void> _signIn() async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() => _submitting = true);
    try {
      final outcome = await _authController.login(
        email: widget.email,
        password: _passwordController.text,
        contextId: _signInContextId,
      );
      if (!mounted) return;
      switch (outcome) {
        case LoginOutcome.authenticated:
          widget.onSignedIn();
        case LoginOutcome.verificationRequired:
          widget.onVerificationRequired(widget.email);
        case LoginOutcome.accountSetupRequired:
          widget.onAccountSetupRequired(widget.email);
        case LoginOutcome.reconnecting:
        case LoginOutcome.superseded:
        case LoginOutcome.failed:
          break;
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final signInError = _authController.signInErrorFor(
      widget.email,
      _signInContextId,
    );
    final isBusy = _submitting || auth.isLoading;
    return AuthScaffold(
      title: 'Enter your password',
      subtitle: '',
      onBack: _changeEmail,
      layout: AuthScaffoldLayout.plain,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (signInError != null) ...[
              AuthErrorBanner(error: signInError),
              const SizedBox(height: AppSpacing.medium),
            ],
            AuthIdentityRow(
              email: widget.email,
              onChange: _changeEmail,
              enabled: !isBusy,
            ),
            const SizedBox(height: AppSpacing.large),
            AuthTextField(
              key: const ValueKey('sign-in-password'),
              controller: _passwordController,
              label: 'Password',
              enabled: !isBusy,
              obscureText: _hidePassword,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              validator: (value) =>
                  (value?.isEmpty ?? true) ? 'Enter your password.' : null,
              onToggleObscure: () =>
                  setState(() => _hidePassword = !_hidePassword),
              onFieldSubmitted: isBusy ? null : (_) => _signIn(),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: const ValueKey('forgot-password'),
                onPressed: isBusy ? null : widget.onForgotPassword,
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.primary,
                ),
                child: Text(
                  'Forgot password?',
                  style: TextStyle(
                    decoration: TextDecoration.underline,
                    decorationColor: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.small),
            TobyPrimaryButton(
              label: isBusy ? 'Signing in…' : 'Sign In',
              fullWidth: true,
              treatment: TobyPrimaryButtonTreatment.flat,
              isLoading: isBusy,
              onPressed: _signIn,
            ),
            const SizedBox(height: 32),
            const AuthHelpDisclosure(
              message: 'Check your email and password, then try again.',
            ),
            const SizedBox(height: AppSpacing.large),
            Text(
              'By signing in, you acknowledge the TOBY TV Terms of Use and '
              'Privacy Policy.',
              style: TextStyle(
                color: context.tobyColors.secondaryText,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
