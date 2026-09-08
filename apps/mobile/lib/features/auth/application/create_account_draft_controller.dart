import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/create_account_draft.dart';

final createAccountDraftProvider =
    NotifierProvider<CreateAccountDraftController, CreateAccountDraft>(
      CreateAccountDraftController.new,
    );

class CreateAccountDraftController extends Notifier<CreateAccountDraft> {
  @override
  CreateAccountDraft build() => const CreateAccountDraft();

  void saveDraft(CreateAccountDraft draft) {
    state = draft;
  }

  void saveAccountDetails({
    required String firstName,
    required String lastName,
    required DateTime birthday,
    required String email,
  }) {
    state = state.copyWith(
      firstName: firstName,
      lastName: lastName,
      birthday: birthday,
      email: email,
      registrationSubmitted: false,
    );
  }

  void saveSummary({required DateTime birthday, required String email}) {
    state = state.copyWith(
      birthday: birthday,
      email: email,
      registrationSubmitted: false,
    );
  }

  void saveMarketingPreference(bool marketingOptIn) {
    state = state.copyWith(marketingOptIn: marketingOptIn);
  }

  void markRegistrationSubmitted() {
    state = state.copyWith(registrationSubmitted: true);
  }

  void startAuthenticatedSetup(String email) {
    state = CreateAccountDraft(
      email: email.trim().toLowerCase(),
      completingAuthenticatedSetup: true,
    );
  }

  void reset() => state = const CreateAccountDraft();
}
