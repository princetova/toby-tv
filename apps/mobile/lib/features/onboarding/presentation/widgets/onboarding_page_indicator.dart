import 'package:flutter/material.dart';

import '../onboarding_layout.dart';

class OnboardingPageIndicator extends StatelessWidget {
  const OnboardingPageIndicator({
    required this.pageCount,
    required this.currentIndex,
    required this.selectedColor,
    required this.unselectedColor,
    required this.semanticDescription,
    super.key,
  }) : assert(pageCount > 0),
       assert(currentIndex >= 0 && currentIndex < pageCount);

  final int pageCount;
  final int currentIndex;
  final Color selectedColor;
  final Color unselectedColor;
  final String semanticDescription;

  @override
  Widget build(BuildContext context) {
    final animationDuration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);

    return Semantics(
      container: true,
      liveRegion: true,
      label: semanticDescription,
      child: ExcludeSemantics(
        child: Row(
          key: const ValueKey('onboarding-page-indicator'),
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var index = 0; index < pageCount; index++) ...[
              if (index > 0)
                const SizedBox(width: OnboardingLayout.indicatorDotGap),
              AnimatedContainer(
                key: ValueKey('onboarding-page-dot-$index'),
                duration: animationDuration,
                width: index == currentIndex
                    ? OnboardingLayout.selectedIndicatorSize
                    : OnboardingLayout.unselectedIndicatorSize,
                height: index == currentIndex
                    ? OnboardingLayout.selectedIndicatorSize
                    : OnboardingLayout.unselectedIndicatorSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: index == currentIndex
                      ? selectedColor
                      : unselectedColor,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
