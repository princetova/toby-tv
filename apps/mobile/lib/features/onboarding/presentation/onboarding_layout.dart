import '../../../design_system/tokens/app_spacing.dart';

abstract final class OnboardingLayout {
  static const double horizontalGutter = AppSpacing.screenHorizontal;
  static const double contentMaxWidth = AppSpacing.onboardingContentMaxWidth;

  static const double minimumSystemCanvasTop = 48;
  static const double headerTopBreathingRoom = 23;
  static const double headerToHeroGap = 22;
  static const double heroToIndicatorGap = 10;
  static const double indicatorToActionsGap = 22;
  static const double bottomBreathingRoom = 24;

  static const double referenceHeroAspectRatio = 0.66;
  static const double maximumHeadlineWidth = 315;
  static const double heroTextBottomInset = 48;
  static const double heroCurveDepth = 20;

  static const double signInVisualWidth = 84;
  static const double signInVisualHeight = 42;
  static const double signInTouchHeight = 48;

  static const double selectedIndicatorSize = 8;
  static const double unselectedIndicatorSize = 7.5;
  static const double indicatorDotGap = 12;

  static const double actionPromptToButtonGap = 12;

  static const double benefitsMaximumHeadlineWidth = 330;
  static const double benefitsMaximumListWidth = 330;
  static const double benefitsHeadlineToListGap = 24;
  static const double benefitRowGap = 16;
  static double topContentPaddingFor(double safeTopInset) {
    final missingCanvasInset = minimumSystemCanvasTop - safeTopInset;
    return headerTopBreathingRoom +
        (missingCanvasInset > 0 ? missingCanvasInset : 0);
  }

  static double carouselHeightFor({
    required double width,
    required double textScale,
  }) {
    final accessibilityHeight = ((textScale - 1).clamp(0.0, 1.5)) * 720;
    return (width / referenceHeroAspectRatio) + accessibilityHeight;
  }
}
