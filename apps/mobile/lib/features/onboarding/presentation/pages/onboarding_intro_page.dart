import 'package:flutter/material.dart';

import '../../models/onboarding_page_data.dart';
import '../widgets/onboarding_hero_card.dart';

class OnboardingIntroPage extends StatelessWidget {
  const OnboardingIntroPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const KeyedSubtree(
      key: ValueKey('onboarding-intro-page'),
      child: OnboardingHeroCard(page: OnboardingPageData.pageOne),
    );
  }
}
