import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/typography/app_text_styles.dart';
import '../../models/onboarding_page_data.dart';
import '../onboarding_layout.dart';
import 'onboarding_hero_shape.dart';

class OnboardingHeroCard extends StatelessWidget {
  const OnboardingHeroCard({required this.page, super.key});

  final OnboardingPageData page;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
        final accessibilityHeight = ((textScale - 1).clamp(0.0, 1.5)) * 560;
        final baseHeight = width / OnboardingLayout.referenceHeroAspectRatio;
        final height = baseHeight + accessibilityHeight;
        final headlineSize = (width * 0.09).clamp(30.0, 34.0);

        return SizedBox(
          key: const ValueKey('onboarding-hero-card'),
          width: double.infinity,
          height: height,
          child: OnboardingHeroShape(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Semantics(
                  image: true,
                  label: page.collageSemanticLabel,
                  child: ExcludeSemantics(
                    child: Image.asset(
                      page.collageAssetPath,
                      key: ValueKey(page.collageAssetPath),
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                      filterQuality: FilterQuality.high,
                    ),
                  ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Color(0x14000000),
                        Color(0x94000000),
                        Color(0xEB000000),
                        Color(0xFF05060A),
                      ],
                      stops: [0.28, 0.52, 0.67, 0.84, 1],
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screenHorizontal,
                      AppSpacing.large,
                      AppSpacing.screenHorizontal,
                      OnboardingLayout.heroTextBottomInset,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: OnboardingLayout.maximumHeadlineWidth,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            page.headline,
                            key: const ValueKey('onboarding-headline'),
                            textAlign: TextAlign.center,
                            style: AppTextStyles.onboardingHeadline.copyWith(
                              fontSize: headlineSize,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.medium),
                          Text(
                            page.supportingText,
                            key: const ValueKey('onboarding-supporting-text'),
                            textAlign: TextAlign.center,
                            style: AppTextStyles.onboardingBody,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
