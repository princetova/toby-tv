import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../design_system/tokens/app_radius.dart';
import '../../../../design_system/tokens/app_spacing.dart';

class AuthIdentityRow extends StatelessWidget {
  const AuthIdentityRow({
    required this.email,
    required this.onChange,
    this.enabled = true,
    super.key,
  });

  final String email;
  final VoidCallback onChange;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Selected email address, $email',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        decoration: BoxDecoration(
          color: context.tobyColors.elevatedSurface,
          borderRadius: BorderRadius.circular(AppRadius.small),
          border: Border.all(color: context.tobyColors.outline),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                email,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: context.tobyColors.primaryText,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.small),
            TextButton(
              onPressed: enabled ? onChange : null,
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.primary,
                disabledForegroundColor: context.tobyColors.secondaryText,
                minimumSize: const Size(48, 44),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: Text(
                'Change',
                style: TextStyle(
                  decoration: TextDecoration.underline,
                  decorationColor: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
