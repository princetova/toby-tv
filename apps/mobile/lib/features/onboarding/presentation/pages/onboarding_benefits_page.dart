import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_radius.dart';
import '../../../../design_system/typography/app_text_styles.dart';
import '../../models/onboarding_page_data.dart';
import '../onboarding_layout.dart';
import '../widgets/onboarding_benefits_background.dart';
import '../widgets/onboarding_benefits_list.dart';

class OnboardingBenefitsPage extends StatelessWidget {
  const OnboardingBenefitsPage({super.key});

  @override
  Widget build(BuildContext context) {
    const page = OnboardingPageData.pageTwo;

    return ClipRRect(
      key: const ValueKey('onboarding-benefits-page'),
      borderRadius: BorderRadius.circular(AppRadius.large),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final headlineSize = (constraints.maxWidth * 0.09).clamp(30.0, 34.0);

          return Stack(
            key: const ValueKey('onboarding-benefits-card'),
            fit: StackFit.expand,
            children: [
              const OnboardingBenefitsBackground(page: page),
              Align(
                alignment: const Alignment(0, 0.30),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OnboardingLayout.horizontalGutter,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        header: true,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth:
                                OnboardingLayout.benefitsMaximumHeadlineWidth,
                          ),
                          child: Text(
                            page.headline,
                            key: const ValueKey('onboarding-benefits-headline'),
                            textAlign: TextAlign.center,
                            style: AppTextStyles.onboardingHeadline.copyWith(
                              fontSize: headlineSize,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(
                        height: OnboardingLayout.benefitsHeadlineToListGap,
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: OnboardingLayout.benefitsMaximumListWidth,
                        ),
                        child: OnboardingBenefitsList(benefits: page.benefits),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
