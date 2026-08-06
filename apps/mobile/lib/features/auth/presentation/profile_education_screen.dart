import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../design_system/components/branding/toby_wordmark.dart';
import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/tokens/app_spacing.dart';

class ProfileEducationScreen extends StatelessWidget {
  const ProfileEducationScreen({required this.onContinue, super.key});

  static const artworkPath = 'assets/images/auth/profile_education_cube.png';

  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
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
                    child: IntrinsicHeight(
                      child: Column(
                        children: [
                          const TobyWordmark(
                            width: 128,
                            alignment: Alignment.center,
                            color: Color(0xFF13A8FF),
                          ),
                          SizedBox(height: compact ? 18 : 34),
                          Semantics(
                            image: true,
                            label: 'Layered TOBY TV profile artwork',
                            child: ExcludeSemantics(
                              child: ClipRect(
                                child: SizedBox(
                                  width: compact ? 250 : 320,
                                  height: compact ? 180 : 250,
                                  child: Transform.scale(
                                    scale: compact ? 1.24 : 1.2,
                                    child: Image.asset(
                                      artworkPath,
                                      key: const ValueKey(artworkPath),
                                      width: compact ? 300 : 370,
                                      height: compact ? 214 : 262,
                                      fit: BoxFit.contain,
                                      filterQuality: FilterQuality.high,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          SizedBox(height: compact ? 18 : 46),
                          const Text(
                            'HOW YOUR PROFILE WORKS',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xFF8B8B91),
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.2,
                            ),
                          ),
                          const SizedBox(height: 26),
                          const Text(
                            'Your profile keeps track of what you watch and where you left off',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              height: 1.45,
                            ),
                          ),
                          const Spacer(),
                          const SizedBox(height: AppSpacing.large),
                          TobyPrimaryButton(
                            label: 'Continue',
                            fullWidth: true,
                            treatment: TobyPrimaryButtonTreatment.flat,
                            onPressed: onContinue,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
