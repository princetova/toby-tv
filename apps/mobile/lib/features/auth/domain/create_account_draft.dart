class CreateAccountDraft {
  const CreateAccountDraft({
    this.firstName = '',
    this.lastName = '',
    this.birthday,
    this.email = '',
    this.marketingOptIn = false,
    this.registrationSubmitted = false,
    this.completingAuthenticatedSetup = false,
  });

  final String firstName;
  final String lastName;
  final DateTime? birthday;
  final String email;
  final bool marketingOptIn;
  final bool registrationSubmitted;
  final bool completingAuthenticatedSetup;

  String get displayName => '${firstName.trim()} ${lastName.trim()}'.trim();

  bool get hasAccountDetails =>
      firstName.trim().isNotEmpty &&
      lastName.trim().isNotEmpty &&
      birthday != null &&
      email.trim().isNotEmpty;

  CreateAccountDraft copyWith({
    String? firstName,
    String? lastName,
    DateTime? birthday,
    bool clearBirthday = false,
    String? email,
    bool? marketingOptIn,
    bool? registrationSubmitted,
    bool? completingAuthenticatedSetup,
  }) {
    return CreateAccountDraft(
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      birthday: clearBirthday ? null : birthday ?? this.birthday,
      email: email ?? this.email,
      marketingOptIn: marketingOptIn ?? this.marketingOptIn,
      registrationSubmitted:
          registrationSubmitted ?? this.registrationSubmitted,
      completingAuthenticatedSetup:
          completingAuthenticatedSetup ?? this.completingAuthenticatedSetup,
    );
  }
}

String formatAccountBirthday(DateTime birthday) {
  final local = birthday.toLocal();
  return '${local.month.toString().padLeft(2, '0')}/'
      '${local.day.toString().padLeft(2, '0')}/'
      '${local.year.toString().padLeft(4, '0')}';
}
