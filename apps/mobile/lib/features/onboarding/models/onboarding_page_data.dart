class OnboardingPageData {
  const OnboardingPageData({
    required this.headline,
    required this.supportingText,
    required this.collageAssetPath,
    required this.collageSemanticLabel,
  });

  static const pageOne = OnboardingPageData(
    headline: 'Movies and shows,\nready in just a few\ntaps',
    supportingText: 'Stream for free. No subscription required.',
    collageAssetPath: 'assets/images/onboarding/onboarding_page_01_collage.png',
    collageSemanticLabel: 'Collage of approved movie and television artwork',
  );

  final String headline;
  final String supportingText;
  final String collageAssetPath;
  final String collageSemanticLabel;
}
