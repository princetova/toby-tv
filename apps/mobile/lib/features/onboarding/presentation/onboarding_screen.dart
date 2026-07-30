import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../design_system/tokens/app_colors.dart';
import 'onboarding_layout.dart';
import 'pages/onboarding_benefits_page.dart';
import 'pages/onboarding_intro_page.dart';
import 'widgets/onboarding_actions.dart';
import 'widgets/onboarding_background_glow.dart';
import 'widgets/onboarding_header.dart';
import 'widgets/onboarding_page_indicator.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    required this.onSignIn,
    required this.onGetStarted,
    super.key,
  });

  final VoidCallback onSignIn;
  final VoidCallback onGetStarted;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _pageCount = 2;

  late final PageController _pageController;
  var _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _handlePageChanged(int index) {
    if (_currentPage == index) {
      return;
    }

    setState(() => _currentPage = index);
  }

  @override
  Widget build(BuildContext context) {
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
          label: 'TOBY TV onboarding, page ${_currentPage + 1} of $_pageCount',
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
                              OnboardingHeader(onSignIn: widget.onSignIn),
                              const SizedBox(
                                height: OnboardingLayout.headerToHeroGap,
                              ),
                              LayoutBuilder(
                                builder: (context, carouselConstraints) {
                                  final textScale =
                                      MediaQuery.textScalerOf(
                                        context,
                                      ).scale(16) /
                                      16;
                                  final carouselHeight =
                                      OnboardingLayout.carouselHeightFor(
                                        width: carouselConstraints.maxWidth,
                                        textScale: textScale,
                                      );

                                  return SizedBox(
                                    key: const ValueKey(
                                      'onboarding-carousel-viewport',
                                    ),
                                    width: double.infinity,
                                    height: carouselHeight,
                                    child: PageView(
                                      key: const ValueKey(
                                        'onboarding-page-view',
                                      ),
                                      controller: _pageController,
                                      onPageChanged: _handlePageChanged,
                                      allowImplicitScrolling: true,
                                      children: const [
                                        OnboardingIntroPage(),
                                        OnboardingBenefitsPage(),
                                      ],
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(
                                height: OnboardingLayout.heroToIndicatorGap,
                              ),
                              OnboardingPageIndicator(
                                pageCount: _pageCount,
                                currentIndex: _currentPage,
                                selectedColor: Colors.white,
                                unselectedColor: const Color(0xFF5D5961),
                                semanticDescription:
                                    'Page ${_currentPage + 1} of $_pageCount',
                              ),
                              const SizedBox(
                                height: OnboardingLayout.indicatorToActionsGap,
                              ),
                              OnboardingActions(
                                onGetStarted: widget.onGetStarted,
                              ),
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
