import 'package:flutter/material.dart';

import '../../tokens/app_radius.dart';
import '../../tokens/app_spacing.dart';
import '../../typography/app_text_styles.dart';

enum TobyPrimaryButtonTreatment { elevated, flat }

class TobyPrimaryButton extends StatelessWidget {
  const TobyPrimaryButton({
    required this.label,
    required this.onPressed,
    this.trailingIcon,
    this.isLoading = false,
    this.isEnabled = true,
    this.fullWidth = false,
    this.treatment = TobyPrimaryButtonTreatment.elevated,
    super.key,
  });

  static const minimumHeight = 56.0;

  final String label;
  final VoidCallback? onPressed;
  final IconData? trailingIcon;
  final bool isLoading;
  final bool isEnabled;
  final bool fullWidth;
  final TobyPrimaryButtonTreatment treatment;

  bool get _canPress => isEnabled && !isLoading && onPressed != null;
  bool get _isFlat => treatment == TobyPrimaryButtonTreatment.flat;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      enabled: _canPress,
      label: isLoading ? '$label, loading' : label,
      child: ExcludeSemantics(
        child: SizedBox(
          key: const ValueKey('toby-primary-button'),
          width: fullWidth ? double.infinity : null,
          child: FilledButton(
            onPressed: _canPress ? onPressed : null,
            style: ButtonStyle(
              minimumSize: const WidgetStatePropertyAll(
                Size(48, minimumHeight),
              ),
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(
                  horizontal: AppSpacing.large,
                  vertical: AppSpacing.medium,
                ),
              ),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.medium),
                ),
              ),
              elevation: _isFlat
                  ? const WidgetStatePropertyAll(0)
                  : WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.pressed) ? 1 : 4,
                    ),
              shadowColor: _isFlat
                  ? const WidgetStatePropertyAll(Colors.transparent)
                  : null,
              surfaceTintColor: _isFlat
                  ? const WidgetStatePropertyAll(Colors.transparent)
                  : null,
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.disabled)) {
                  return scheme.primary.withValues(alpha: 0.42);
                }
                if (states.contains(WidgetState.pressed)) {
                  return Color.alphaBlend(
                    Colors.black.withValues(alpha: 0.16),
                    scheme.primary,
                  );
                }
                return scheme.primary;
              }),
              foregroundColor: WidgetStatePropertyAll(scheme.onPrimary),
              overlayColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.focused)) {
                  return scheme.onPrimary.withValues(alpha: 0.12);
                }
                if (states.contains(WidgetState.pressed)) {
                  return Colors.black.withValues(alpha: 0.16);
                }
                return null;
              }),
              side: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.focused)) {
                  return BorderSide(color: scheme.onPrimary, width: 1.5);
                }
                return _isFlat
                    ? BorderSide.none
                    : const BorderSide(color: Colors.transparent, width: 1.5);
              }),
            ),
            child: isLoading
                ? SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(
                      color: scheme.onPrimary,
                      strokeWidth: 2.4,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          label,
                          overflow: TextOverflow.fade,
                          softWrap: false,
                          style: AppTextStyles.buttonLabel,
                        ),
                      ),
                      if (trailingIcon case final icon?) ...[
                        const SizedBox(width: AppSpacing.small),
                        Icon(icon, size: 22),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
