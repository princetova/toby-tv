import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../design_system/components/branding/toby_wordmark.dart';
import '../../../../design_system/tokens/app_radius.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/typography/app_text_styles.dart';
import '../onboarding_layout.dart';

class OnboardingHeader extends StatelessWidget {
  const OnboardingHeader({required this.onSignIn, super.key});

  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(15) / 15;
        final wordmarkFraction = textScale > 1.3 ? 0.26 : 0.315;
        final wordmarkWidth = (constraints.maxWidth * wordmarkFraction).clamp(
          80.0,
          112.0,
        );

        return Row(
          key: const ValueKey('onboarding-header'),
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            TobyWordmark(width: wordmarkWidth),
            const Spacer(),
            const SizedBox(width: AppSpacing.small),
            SizedBox(
              key: const ValueKey('onboarding-sign-in'),
              width: OnboardingLayout.signInVisualWidth,
              height: OnboardingLayout.signInTouchHeight,
              child: TextButton(
                onPressed: onSignIn,
                style: ButtonStyle(
                  minimumSize: const WidgetStatePropertyAll(
                    Size(
                      OnboardingLayout.signInVisualWidth,
                      OnboardingLayout.signInTouchHeight,
                    ),
                  ),
                  padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                  foregroundColor: WidgetStatePropertyAll(
                    context.tobyColors.primaryText,
                  ),
                  overlayColor: WidgetStatePropertyAll(
                    context.tobyColors.selectedSurface,
                  ),
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.medium),
                    ),
                  ),
                ),
                child: Material(
                  key: const ValueKey('onboarding-sign-in-visual'),
                  elevation: 0,
                  color: context.tobyColors.layeredSurface,
                  surfaceTintColor: Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadius.medium),
                  child: SizedBox(
                    width: OnboardingLayout.signInVisualWidth,
                    height: OnboardingLayout.signInVisualHeight,
                    child: Center(
                      child: Text(
                        'Sign In',
                        style: AppTextStyles.compactAction.copyWith(
                          color: context.tobyColors.primaryText,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
