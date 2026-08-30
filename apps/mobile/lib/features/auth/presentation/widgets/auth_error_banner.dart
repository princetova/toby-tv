import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../domain/auth_models.dart';

class AuthErrorBanner extends StatelessWidget {
  const AuthErrorBanner({required this.error, super.key});

  final Object error;

  @override
  Widget build(BuildContext context) {
    final message = error is AuthApiException
        ? (error as AuthApiException).message
        : 'Something went wrong. Please try again.';
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey('auth-error-banner'),
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: context.tobyColors.error.withValues(alpha: 0.12),
          border: Border.all(
            color: context.tobyColors.error.withValues(alpha: 0.7),
          ),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline_rounded, color: context.tobyColors.error),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: context.tobyColors.error, height: 1.35),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
