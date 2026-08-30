import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/tokens/app_spacing.dart';
import 'auth_validators.dart';
import 'widgets/auth_help_disclosure.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/auth_text_field.dart';

class SignInEmailScreen extends StatefulWidget {
  const SignInEmailScreen({
    required this.onBack,
    required this.onContinue,
    required this.onCreateAccount,
    super.key,
  });

  final VoidCallback onBack;
  final ValueChanged<String> onContinue;
  final VoidCallback onCreateAccount;

  @override
  State<SignInEmailScreen> createState() => _SignInEmailScreenState();
}

class _SignInEmailScreenState extends State<SignInEmailScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  void _continue() {
    if (_formKey.currentState?.validate() ?? false) {
      widget.onContinue(_emailController.text.trim().toLowerCase());
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Enter your email to sign in',
      subtitle: '',
      onBack: widget.onBack,
      layout: AuthScaffoldLayout.plain,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AuthTextField(
              key: const ValueKey('sign-in-email'),
              controller: _emailController,
              label: 'Email address',
              validator: AuthValidators.email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              onFieldSubmitted: (_) => _continue(),
            ),
            const SizedBox(height: AppSpacing.medium),
            TobyPrimaryButton(
              label: 'Continue',
              fullWidth: true,
              treatment: TobyPrimaryButtonTreatment.flat,
              onPressed: _continue,
            ),
            const SizedBox(height: 32),
            const AuthHelpDisclosure(
              message:
                  'Check that your email address is correct, then try again.',
            ),
            const SizedBox(height: AppSpacing.large),
            Text(
              'By continuing, you agree to the TOBY TV Terms of Use and '
              'acknowledge the Privacy Policy.',
              style: TextStyle(
                color: context.tobyColors.secondaryText,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            const SizedBox(height: AppSpacing.medium),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'New to TOBY TV?',
                  style: TextStyle(
                    color: context.tobyColors.secondaryText,
                    fontSize: 14,
                  ),
                ),
                TextButton(
                  onPressed: widget.onCreateAccount,
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.primary,
                  ),
                  child: const Text('Create account'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
