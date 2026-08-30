import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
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
      'Offline video downloads are not enabled in this build. The Downloads area reports this honestly.',
    ),
    (
      'Email verification',
      'Open the latest verification link, return to TOBY TV, and choose Check verification status.',
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Help and Support')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
        children: [
          Text(
            'How can we help?',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: AppSpacing.small),
          Text(
            'Find quick answers for common TOBY TV tasks.',
            style: TextStyle(color: context.tobyColors.subduedText),
          ),
          const SizedBox(height: AppSpacing.large),
          Material(
            color: context.tobyColors.layeredSurface,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.large),
              side: BorderSide(color: context.tobyColors.subtleBorder),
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
                        style: TextStyle(color: context.tobyColors.subduedText),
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
  );
}
