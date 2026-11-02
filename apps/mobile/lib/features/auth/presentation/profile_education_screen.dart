import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/branding/toby_wordmark.dart';
import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../profile/presentation/widgets/profile_cinematic_artwork.dart';

class ProfileEducationScreen extends StatelessWidget {
  const ProfileEducationScreen({required this.onContinue, super.key});

  static const artworkPath = ProfileCinematicArtwork.assetPath;

  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final colors = context.tobyColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: colors.pageBackground,
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.35),
              radius: 0.95,
              colors: [
                Color.alphaBlend(
                  Theme.of(
                    context,
                  ).colorScheme.primary.withValues(alpha: isDark ? 0.2 : 0.08),
                  colors.pageBackground,
                ),
                colors.pageBackground,
                colors.pageBackground,
              ],
              stops: const [0, 0.5, 1],
            ),
          ),
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxHeight < 650;
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: 520,
                        minHeight: (constraints.maxHeight - 36).clamp(
                          0,
                          double.infinity,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            children: [
                              const TobyWordmark(
                                width: 128,
                                alignment: Alignment.center,
                                color: Color(0xFF13A8FF),
                              ),
                              SizedBox(height: compact ? 18 : 34),
                              ProfileCinematicArtwork(
                                size: compact ? 235 : 310,
                                glowStrength: 0.85,
                              ),
                              SizedBox(height: compact ? 18 : 46),
                              Text(
                                'HOW YOUR PROFILE WORKS',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: colors.secondaryText,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.2,
                                ),
                              ),
                              const SizedBox(height: 26),
                              Text(
                                'Your profile keeps track of what you watch and where you left off',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: colors.primaryText,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.only(
                              top: AppSpacing.large,
                            ),
                            child: TobyPrimaryButton(
                              label: 'Continue',
                              fullWidth: true,
                              treatment: TobyPrimaryButtonTreatment.flat,
                              onPressed: onContinue,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
