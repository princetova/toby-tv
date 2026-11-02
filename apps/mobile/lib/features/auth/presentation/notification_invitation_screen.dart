import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import 'widgets/sign_up_scaffold.dart';

class NotificationInvitationScreen extends StatefulWidget {
  const NotificationInvitationScreen({
    required this.onBack,
    required this.onContinue,
    this.onRequestPermission,
    super.key,
  });

  final VoidCallback onBack;
  final VoidCallback onContinue;
  final Future<void> Function()? onRequestPermission;

  @override
  State<NotificationInvitationScreen> createState() =>
      _NotificationInvitationScreenState();
}

class _NotificationInvitationScreenState
    extends State<NotificationInvitationScreen> {
  var _isRequesting = false;
  String? _error;

  Future<void> _turnOnNotifications() async {
    if (_isRequesting) return;
    final request = widget.onRequestPermission;
    if (request == null) {
      widget.onContinue();
      return;
    }
    setState(() {
      _isRequesting = true;
      _error = null;
    });
    try {
      await request();
      if (mounted) widget.onContinue();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Notifications could not be enabled. Try again or choose Not now.',
        );
      }
    } finally {
      if (mounted) setState(() => _isRequesting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SignUpScaffold(
      title: 'Sign up',
      onBack: widget.onBack,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              key: const ValueKey('notification-icon'),
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: AppColors.brandBlue.withValues(alpha: 0.14),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF1A95FF), width: 1.5),
              ),
              child: const Icon(
                Icons.notifications_none_rounded,
                color: Color(0xFF2AA8FF),
                size: 42,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.extraLarge),
          Text(
            'Turn on notifications?',
            style: TextStyle(
              color: context.tobyColors.primaryText,
              fontSize: 38,
              fontWeight: FontWeight.w700,
              height: 1.06,
              letterSpacing: -0.7,
            ),
          ),
          const SizedBox(height: AppSpacing.large),
          Text(
            'Don’t miss new releases, episodes and important account activity. Get useful watchlist reminders and recommendations.',
            style: TextStyle(
              color: context.tobyColors.primaryText,
              fontSize: 19,
              height: 1.45,
            ),
          ),
          if (_error case final error?) ...[
            const SizedBox(height: AppSpacing.medium),
            Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: TextStyle(color: context.tobyColors.error, height: 1.35),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.extraLarge),
          TobyPrimaryButton(
            label: 'Turn on notifications',
            fullWidth: true,
            treatment: TobyPrimaryButtonTreatment.flat,
            isLoading: _isRequesting,
            onPressed: _turnOnNotifications,
          ),
          const SizedBox(height: AppSpacing.medium),
          OutlinedButton(
            key: const ValueKey('notification-not-now'),
            onPressed: _isRequesting ? null : widget.onContinue,
            style: OutlinedButton.styleFrom(
              foregroundColor: context.tobyColors.primaryText,
              minimumSize: const Size(double.infinity, 54),
              side: BorderSide(color: context.tobyColors.outline),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Not now',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
