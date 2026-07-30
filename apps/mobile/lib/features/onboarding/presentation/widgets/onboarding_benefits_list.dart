import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/typography/app_text_styles.dart';
import '../onboarding_layout.dart';

class OnboardingBenefitsList extends StatelessWidget {
  const OnboardingBenefitsList({required this.benefits, super.key});

  final List<String> benefits;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('onboarding-benefits-list'),
      children: [
        for (var index = 0; index < benefits.length; index++) ...[
          if (index > 0) const SizedBox(height: OnboardingLayout.benefitRowGap),
          _OnboardingBenefitItem(
            key: ValueKey('onboarding-benefit-$index'),
            benefit: benefits[index],
          ),
        ],
      ],
    );
  }
}

class _OnboardingBenefitItem extends StatelessWidget {
  const _OnboardingBenefitItem({required this.benefit, super.key});

  final String benefit;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: benefit,
      child: ExcludeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(
              width: 24,
              child: Icon(
                Icons.check_rounded,
                key: ValueKey('onboarding-benefit-check'),
                color: AppColors.brandBlue,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                benefit,
                style: AppTextStyles.onboardingBody.copyWith(
                  fontWeight: FontWeight.w500,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
