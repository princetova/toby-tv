import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_colors.dart';
import '../../models/onboarding_page_data.dart';

class OnboardingBenefitsBackground extends StatelessWidget {
  const OnboardingBenefitsBackground({required this.page, super.key});

  final OnboardingPageData page;

  @override
  Widget build(BuildContext context) {
    return Stack(
      key: const ValueKey('onboarding-benefits-background'),
      fit: StackFit.expand,
      children: [
        Semantics(
          image: true,
          label: page.collageSemanticLabel,
          child: ExcludeSemantics(
            child: Image.asset(
              page.collageAssetPath,
              key: const ValueKey('onboarding-benefits-collage'),
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              filterQuality: FilterQuality.high,
            ),
          ),
        ),
        IgnorePointer(
          child: ExcludeSemantics(
            child: Stack(
              fit: StackFit.expand,
              children: [
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xD9000000),
                        Color(0x52000000),
                        Colors.transparent,
                      ],
                      stops: [0, 0.18, 0.38],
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
                        Color(0x24000000),
                        Color(0xC9000000),
                        Color(0xF5000A14),
                        Color(0xE603315C),
                      ],
                      stops: [0.18, 0.38, 0.58, 0.76, 1],
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0, 1.16),
                      radius: 0.92,
                      colors: [
                        AppColors.brandBlue.withValues(alpha: 0.54),
                        AppColors.brandBlue.withValues(alpha: 0.18),
                        AppColors.brandBlue.withValues(alpha: 0),
                      ],
                      stops: const [0, 0.52, 1],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
