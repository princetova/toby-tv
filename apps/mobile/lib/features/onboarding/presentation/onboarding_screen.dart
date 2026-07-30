import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../design_system/tokens/app_colors.dart';
import '../models/onboarding_page_data.dart';
import 'onboarding_layout.dart';
import 'widgets/onboarding_actions.dart';
import 'widgets/onboarding_background_glow.dart';
import 'widgets/onboarding_header.dart';
import 'widgets/onboarding_hero_card.dart';
import 'widgets/onboarding_page_indicator.dart';

class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({
    required this.onSignIn,
    required this.onGetStarted,
    super.key,
  });

  final VoidCallback onSignIn;
  final VoidCallback onGetStarted;

  @override
  Widget build(BuildContext context) {
    const page = OnboardingPageData.pageOne;
    final safeTopInset = MediaQuery.paddingOf(context).top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: AppColors.splashBackground,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        key: const ValueKey('onboarding-screen'),
        backgroundColor: AppColors.splashBackground,
        body: Semantics(
          container: true,
          label: 'TOBY TV onboarding',
          child: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: AppColors.splashBackground),
              const Positioned.fill(child: OnboardingBackgroundGlow()),
              SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final topPadding = OnboardingLayout.topContentPaddingFor(
                      safeTopInset,
                    );
                    final minimumHeight =
                        (constraints.maxHeight -
                                topPadding -
                                OnboardingLayout.bottomBreathingRoom)
                            .clamp(0.0, double.infinity);

                    return SingleChildScrollView(
                      key: const ValueKey('onboarding-scroll-view'),
                      padding: EdgeInsets.fromLTRB(
                        OnboardingLayout.horizontalGutter,
                        topPadding,
                        OnboardingLayout.horizontalGutter,
                        OnboardingLayout.bottomBreathingRoom,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          key: const ValueKey('onboarding-content-column'),
                          constraints: BoxConstraints(
                            maxWidth: OnboardingLayout.contentMaxWidth,
                            minHeight: minimumHeight,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              OnboardingHeader(onSignIn: onSignIn),
                              const SizedBox(
                                height: OnboardingLayout.headerToHeroGap,
                              ),
                              const OnboardingHeroCard(page: page),
                              const SizedBox(
                                height: OnboardingLayout.heroToIndicatorGap,
                              ),
                              const OnboardingPageIndicator(
                                pageCount: 2,
                                currentIndex: 0,
                                selectedColor: Colors.white,
                                unselectedColor: Color(0xFF5D5961),
                                semanticDescription: 'Page 1 of 2',
                              ),
                              const SizedBox(
                                height: OnboardingLayout.indicatorToActionsGap,
                              ),
                              OnboardingActions(onGetStarted: onGetStarted),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
