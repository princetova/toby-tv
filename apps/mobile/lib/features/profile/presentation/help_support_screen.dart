import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/surfaces/toby_presentation.dart';
import '../../../design_system/tokens/app_radius.dart';
import '../../../design_system/tokens/app_spacing.dart';

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  static const _faqs = <(String, String)>[
    (
      'Account and sign-in',
      'Use your verified email and password. Password reset emails are sent through Firebase Authentication.',
    ),
    (
      'Playback',
      'Check your connection, then use Retry to request a fresh protected playback session.',
    ),
    (
      'Downloads',
      'Save available movies in the Android or iOS app. Downloads and Storage show offline readiness and device usage; a browser does not store offline video.',
    ),
    (
      'Email verification',
      'Open the latest verification link, return to TOBY TV, and choose Check verification status.',
    ),
  ];

  @override
  Widget build(BuildContext context) => TobyPresentation(
    builder: (context) => Scaffold(
      appBar: AppBar(title: const Text('Help and Support')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
          children: [
            const TobySectionIntro(
              eyebrow: 'Support',
              title: 'How can we help?',
              description: 'Quick answers. Back to your story.',
            ),
            const SizedBox(height: AppSpacing.large),
            Material(
              color: context.tobyColors.layeredSurface,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.large),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final faq in _faqs)
                    ExpansionTile(
                      title: Text(faq.$1),
                      childrenPadding: const EdgeInsets.fromLTRB(
                        AppSpacing.medium,
                        0,
                        AppSpacing.medium,
                        AppSpacing.medium,
                      ),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          faq.$2,
                          style: TextStyle(
                            color: context.tobyColors.subduedText,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.large),
            Container(
              padding: const EdgeInsets.all(AppSpacing.medium),
              decoration: BoxDecoration(
                color: context.tobyColors.infoSurface,
                borderRadius: BorderRadius.circular(AppRadius.large),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Need more help?',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: AppSpacing.small),
                  Text(
                    'A verified TOBY TV support channel has not been published yet. Do not send passwords, verification links, or payment details to unofficial contacts.',
                    style: TextStyle(color: context.tobyColors.subduedText),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
