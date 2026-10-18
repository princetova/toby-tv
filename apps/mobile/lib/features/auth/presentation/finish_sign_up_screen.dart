import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../legal/legal_urls.dart';
import '../application/auth_controller.dart';
import '../domain/auth_password.dart';
import '../domain/create_account_draft.dart';
import 'account_details_screen.dart';
import 'auth_validators.dart';
import 'widgets/auth_error_banner.dart';
import 'widgets/auth_text_field.dart';
import 'widgets/sign_up_scaffold.dart';

class FinishSignUpScreen extends ConsumerStatefulWidget {
  const FinishSignUpScreen({
    required this.draft,
    required this.onBack,
    required this.onVerificationRequired,
    this.onAccountSetupCompleted,
    this.datePicker,
    this.onTermsOfUse,
    this.onPrivacyPolicy,
    this.onMarketingPreferenceChanged,
    super.key,
  });

  final CreateAccountDraft draft;
  final ValueChanged<CreateAccountDraft> onBack;
  final ValueChanged<String> onVerificationRequired;
  final VoidCallback? onAccountSetupCompleted;
  final AccountDatePicker? datePicker;
  final VoidCallback? onTermsOfUse;
  final VoidCallback? onPrivacyPolicy;
  final ValueChanged<bool>? onMarketingPreferenceChanged;

  @override
  ConsumerState<FinishSignUpScreen> createState() => _FinishSignUpScreenState();
}

class _FinishSignUpScreenState extends ConsumerState<FinishSignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _birthdayController;
  late final TextEditingController _emailController;
  final _passwordController = TextEditingController();
  final _confirmationController = TextEditingController();
  late DateTime _birthday;
  var _hidePassword = true;
  var _hideConfirmation = true;
  late bool _marketingOptIn;

  @override
  void initState() {
    super.initState();
    _birthday = widget.draft.birthday!;
    _birthdayController = TextEditingController(
      text: formatAccountBirthday(_birthday),
    );
    _emailController = TextEditingController(text: widget.draft.email);
    _marketingOptIn = widget.draft.marketingOptIn;
    _passwordController.addListener(_refreshPasswordGuide);
    _confirmationController.addListener(_refreshPasswordGuide);
  }

  @override
  void dispose() {
    _birthdayController.dispose();
    _emailController.dispose();
    _passwordController
      ..removeListener(_refreshPasswordGuide)
      ..dispose();
    _confirmationController
      ..removeListener(_refreshPasswordGuide)
      ..dispose();
    super.dispose();
  }

  void _refreshPasswordGuide() {
    if (mounted) {
      setState(() {});
    }
  }

  CreateAccountDraft get _currentDraft => widget.draft.copyWith(
    birthday: _birthday,
    email: _emailController.text,
    marketingOptIn: _marketingOptIn,
    registrationSubmitted: false,
  );

  Future<void> _chooseBirthday() async {
    final today = DateTime.now();
    final picker = widget.datePicker;
    final selected = picker == null
        ? await showDatePicker(
            context: context,
            initialDate: _birthday,
            firstDate: DateTime(1900),
            lastDate: today,
            helpText: 'Choose your birthday',
          )
        : await picker(context, _birthday);
    if (selected != null && mounted) {
      setState(() {
        _birthday = DateTime(selected.year, selected.month, selected.day);
        _birthdayController.text = formatAccountBirthday(_birthday);
      });
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final success = widget.draft.completingAuthenticatedSetup
        ? await ref
              .read(authControllerProvider.notifier)
              .completeAccountSetup(
                displayName: widget.draft.displayName,
                marketingOptIn: _marketingOptIn,
              )
        : await ref
              .read(authControllerProvider.notifier)
              .register(
                displayName: widget.draft.displayName,
                email: _emailController.text,
                password: _passwordController.text,
                marketingOptIn: _marketingOptIn,
              );
    if (success && mounted) {
      if (widget.draft.completingAuthenticatedSetup) {
        widget.onAccountSetupCompleted?.call();
      } else {
        widget.onVerificationRequired(
          _emailController.text.trim().toLowerCase(),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final length = AuthPassword.codePointLength(_passwordController.text);
    final passwordValid =
        AuthValidators.password(_passwordController.text) == null;
    final confirmationMatches =
        _confirmationController.text.isNotEmpty &&
        AuthPassword.normalizeNfc(_confirmationController.text) ==
            AuthPassword.normalizeNfc(_passwordController.text);
    return SignUpScaffold(
      title: widget.draft.completingAuthenticatedSetup
          ? 'Complete account setup'
          : 'Finish sign up',
      onBack: () => widget.onBack(_currentDraft),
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
              key: const ValueKey('finish-birthday'),
              controller: _birthdayController,
              label: 'Birthday (mm/dd/yyyy)',
              readOnly: true,
              enabled: !auth.isLoading,
              onTap: _chooseBirthday,
              validator: (_) => AuthValidators.birthday(_birthday),
              suffixIcon: IconButton(
                tooltip: 'Change birthday',
                onPressed: auth.isLoading ? null : _chooseBirthday,
                icon: const Icon(Icons.expand_more_rounded),
              ),
            ),
            const SizedBox(height: AppSpacing.small),
            AuthTextField(
              key: const ValueKey('finish-email'),
              controller: _emailController,
              label: 'Email address',
              enabled:
                  !auth.isLoading && !widget.draft.completingAuthenticatedSetup,
              validator: AuthValidators.email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 7, left: 2),
              child: Text(
                'We’ll email you with verification and important account updates.',
                style: TextStyle(
                  color: context.tobyColors.secondaryText,
                  height: 1.35,
                ),
              ),
            ),
            if (!widget.draft.completingAuthenticatedSetup) ...[
              const SizedBox(height: AppSpacing.medium),
              AuthTextField(
                key: const ValueKey('finish-password'),
                controller: _passwordController,
                label: 'Password',
                enabled: !auth.isLoading,
                validator: AuthValidators.password,
                obscureText: _hidePassword,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newPassword],
                onToggleObscure: () =>
                    setState(() => _hidePassword = !_hidePassword),
              ),
              const SizedBox(height: AppSpacing.small),
              AuthTextField(
                key: const ValueKey('finish-confirm-password'),
                controller: _confirmationController,
                label: 'Confirm password',
                enabled: !auth.isLoading,
                validator: (value) {
                  final passwordError = AuthValidators.password(value);
                  if (passwordError != null) {
                    return passwordError;
                  }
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
              const SizedBox(height: AppSpacing.small),
              Semantics(
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _PasswordGuideLine(
                      satisfied: passwordValid,
                      text: length > 128
                          ? '$length of 128 characters — shorten your password.'
                          : '$length of 15 minimum characters entered.',
                    ),
                    const _PasswordGuideLine(
                      satisfied: true,
                      text: 'Spaces and memorable passphrases are allowed.',
                    ),
                    if (_confirmationController.text.isNotEmpty)
                      _PasswordGuideLine(
                        satisfied: confirmationMatches,
                        text: confirmationMatches
                            ? 'Passwords match.'
                            : 'Passwords do not match yet.',
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.medium),
            _LegalAgreement(
              onTermsOfUse: widget.onTermsOfUse,
              onPrivacyPolicy: widget.onPrivacyPolicy,
            ),
            const SizedBox(height: AppSpacing.medium),
            TobyPrimaryButton(
              label: auth.isLoading
                  ? widget.draft.completingAuthenticatedSetup
                        ? 'Completing setup…'
                        : 'Creating your account…'
                  : widget.draft.completingAuthenticatedSetup
                  ? 'Complete setup'
                  : 'Agree and continue',
              fullWidth: true,
              treatment: TobyPrimaryButtonTreatment.flat,
              isLoading: auth.isLoading,
              onPressed: _submit,
            ),
            const SizedBox(height: AppSpacing.medium),
            CheckboxListTile(
              key: const ValueKey('finish-marketing'),
              value: _marketingOptIn,
              onChanged: auth.isLoading
                  ? null
                  : (value) {
                      final marketingOptIn = value ?? false;
                      setState(() => _marketingOptIn = marketingOptIn);
                      widget.onMarketingPreferenceChanged?.call(marketingOptIn);
                    },
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              activeColor: AppColors.brandBlue,
              title: Text(
                'Send me occasional TOBY TV news, new-release updates and recommendations.',
                style: TextStyle(
                  color: context.tobyColors.primaryText,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PasswordGuideLine extends StatelessWidget {
  const _PasswordGuideLine({required this.satisfied, required this.text});

  final bool satisfied;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            satisfied ? Icons.check_circle_outline : Icons.info_outline,
            size: 16,
            color: satisfied
                ? context.tobyColors.success
                : context.tobyColors.secondaryText,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: satisfied
                    ? context.tobyColors.success
                    : context.tobyColors.secondaryText,
                fontSize: 13,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegalAgreement extends StatelessWidget {
  const _LegalAgreement({this.onTermsOfUse, this.onPrivacyPolicy});

  final VoidCallback? onTermsOfUse;
  final VoidCallback? onPrivacyPolicy;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: context.tobyColors.primaryText,
      fontSize: 14,
      height: 1.4,
    );
    final linkStyle = TextButton.styleFrom(
      foregroundColor: Theme.of(context).colorScheme.primary,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      minimumSize: Size.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    final linkTextStyle = TextStyle(
      fontSize: 14,
      height: 1.4,
      decoration: TextDecoration.underline,
      decorationColor: Theme.of(context).colorScheme.primary,
    );
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          'By selecting Agree and continue, you agree to the TOBY TV ',
          style: style,
        ),
        TextButton(
          onPressed:
              onTermsOfUse ??
              () => unawaited(openTobyLegalUrl(TobyLegalUrls.terms)),
          style: linkStyle,
          child: Text('Terms of Use', style: linkTextStyle),
        ),
        Text(' and acknowledge the ', style: style),
        TextButton(
          onPressed:
              onPrivacyPolicy ??
              () => unawaited(openTobyLegalUrl(TobyLegalUrls.privacy)),
          style: linkStyle,
          child: Text('Privacy Policy', style: linkTextStyle),
        ),
        Text('.', style: style),
      ],
    );
  }
}
