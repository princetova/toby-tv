class OnboardingPageData {
  const OnboardingPageData({
    required this.headline,
    required this.collageAssetPath,
    required this.collageSemanticLabel,
    this.supportingText,
    this.benefits = const [],
  });

  static const pageOne = OnboardingPageData(
    headline: 'Movies and shows,\nready in just a few\ntaps',
    supportingText: 'Stream for free. No subscription required.',
    collageAssetPath: 'assets/images/onboarding/onboarding_page_01_collage.png',
    collageSemanticLabel: 'Collage of approved movie and television artwork',
  );

  static const pageTwo = OnboardingPageData(
    headline: 'Ready for endless\nentertainment?',
    benefits: [
      'Watch movies and shows offline',
      'Fresh titles added regularly',
      'No subscription required',
    ],
    collageAssetPath: 'assets/images/onboarding/onboarding_page_01_collage.png',
    collageSemanticLabel: 'Collage of approved movie and television artwork',
  );

  final String headline;
  final String? supportingText;
  final List<String> benefits;
  final String collageAssetPath;
  final String collageSemanticLabel;
}
