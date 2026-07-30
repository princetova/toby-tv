import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_colors.dart';

class OnboardingBackgroundGlow extends StatelessWidget {
  const OnboardingBackgroundGlow({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Stack(
          key: const ValueKey('onboarding-background-glow'),
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    AppColors.brandBlue.withValues(alpha: 0.04),
                    AppColors.brandBlue.withValues(alpha: 0.18),
                    AppColors.brandBlue.withValues(alpha: 0.50),
                  ],
                  stops: const [0.34, 0.54, 0.76, 1],
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, 1.16),
                  radius: 0.94,
                  colors: [
                    AppColors.brandBlue.withValues(alpha: 0.52),
                    AppColors.brandBlue.withValues(alpha: 0.20),
                    AppColors.brandBlue.withValues(alpha: 0),
                  ],
                  stops: const [0, 0.48, 1],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
