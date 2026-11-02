import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../domain/create_account_draft.dart';
import 'auth_validators.dart';
import 'widgets/auth_text_field.dart';
import 'widgets/sign_up_scaffold.dart';

typedef AccountDatePicker =
    Future<DateTime?> Function(BuildContext context, DateTime? initialDate);

class AccountDetailsScreen extends StatefulWidget {
  const AccountDetailsScreen({
    required this.draft,
    required this.onBack,
    required this.onContinue,
    this.datePicker,
    this.lockEmail = false,
    super.key,
  });

  final CreateAccountDraft draft;
  final ValueChanged<CreateAccountDraft> onBack;
  final ValueChanged<CreateAccountDraft> onContinue;
  final AccountDatePicker? datePicker;
  final bool lockEmail;

  @override
  State<AccountDetailsScreen> createState() => _AccountDetailsScreenState();
}

class _AccountDetailsScreenState extends State<AccountDetailsScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _firstNameController;
  late final TextEditingController _lastNameController;
  late final TextEditingController _birthdayController;
  late final TextEditingController _emailController;
  DateTime? _birthday;

  @override
  void initState() {
    super.initState();
    _firstNameController = TextEditingController(text: widget.draft.firstName);
    _lastNameController = TextEditingController(text: widget.draft.lastName);
    _birthday = widget.draft.birthday;
    _birthdayController = TextEditingController(
      text: _birthday == null ? '' : formatAccountBirthday(_birthday!),
    );
    _emailController = TextEditingController(text: widget.draft.email);
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _birthdayController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  CreateAccountDraft get _currentDraft => widget.draft.copyWith(
    firstName: _firstNameController.text,
    lastName: _lastNameController.text,
    birthday: _birthday,
    clearBirthday: _birthday == null,
    email: _emailController.text,
    registrationSubmitted: false,
  );

  Future<void> _chooseBirthday() async {
    final today = DateTime.now();
    final picker = widget.datePicker;
    final selected = picker == null
        ? await showDatePicker(
            context: context,
            initialDate: _birthday ?? DateTime(today.year - 18),
            firstDate: DateTime(1900),
            lastDate: today,
            helpText: 'Choose your birthday',
          )
        : await picker(context, _birthday);
    if (selected != null && mounted) {
      setState(() {
        _birthday = DateTime(selected.year, selected.month, selected.day);
        _birthdayController.text = formatAccountBirthday(_birthday!);
      });
      _formKey.currentState?.validate();
    }
  }

  void _continue() {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    widget.onContinue(_currentDraft);
  }

  @override
  Widget build(BuildContext context) {
    return SignUpScaffold(
      title: widget.lockEmail ? 'Complete account setup' : 'Sign up',
      onBack: () => widget.onBack(_currentDraft),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AuthTextField(
              key: const ValueKey('account-first-name'),
              controller: _firstNameController,
              label: 'First name',
              validator: AuthValidators.firstName,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.givenName],
            ),
            const SizedBox(height: AppSpacing.medium),
            AuthTextField(
              key: const ValueKey('account-last-name'),
              controller: _lastNameController,
              label: 'Last name',
              validator: AuthValidators.lastName,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.familyName],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 7, left: 2),
              child: Text(
                'Use the name you want shown on your TOBY TV account.',
                style: TextStyle(
                  color: context.tobyColors.secondaryText,
                  height: 1.35,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.medium),
            AuthTextField(
              key: const ValueKey('account-birthday'),
              controller: _birthdayController,
              label: 'Birthday (mm/dd/yyyy)',
              readOnly: true,
              onTap: _chooseBirthday,
              validator: (_) => AuthValidators.birthday(_birthday),
              suffixIcon: IconButton(
                tooltip: 'Choose birthday',
                onPressed: _chooseBirthday,
                icon: const Icon(Icons.calendar_month_outlined),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 7, left: 2),
              child: Text(
                'Your birthday won’t be shown to other viewers.',
                style: TextStyle(
                  color: context.tobyColors.secondaryText,
                  height: 1.35,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.medium),
            AuthTextField(
              key: const ValueKey('account-email'),
              controller: _emailController,
              label: 'Email address',
              enabled: !widget.lockEmail,
              validator: AuthValidators.email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              onFieldSubmitted: (_) => _continue(),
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
            const SizedBox(height: AppSpacing.large),
            TobyPrimaryButton(
              label: 'Continue',
              fullWidth: true,
              treatment: TobyPrimaryButtonTreatment.flat,
              onPressed: _continue,
            ),
          ],
        ),
      ),
    );
  }
}
