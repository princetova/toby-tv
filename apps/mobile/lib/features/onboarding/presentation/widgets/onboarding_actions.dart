import 'package:flutter/material.dart';

import '../../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../../design_system/typography/app_text_styles.dart';
import '../onboarding_layout.dart';

class OnboardingActions extends StatelessWidget {
  const OnboardingActions({required this.onGetStarted, super.key});

  final VoidCallback onGetStarted;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('onboarding-actions'),
      children: [
        const Text(
          'New to TOBY TV?',
          key: ValueKey('onboarding-account-prompt'),
          textAlign: TextAlign.center,
          style: AppTextStyles.actionPrompt,
        ),
        const SizedBox(height: OnboardingLayout.actionPromptToButtonGap),
        TobyPrimaryButton(
          label: 'Get Started',
          trailingIcon: Icons.arrow_forward_rounded,
          fullWidth: true,
          onPressed: onGetStarted,
        ),
      ],
    );
  }
}
