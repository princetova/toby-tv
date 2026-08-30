import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../design_system/tokens/app_spacing.dart';

class AuthHelpDisclosure extends StatefulWidget {
  const AuthHelpDisclosure({required this.message, super.key});

  final String message;

  @override
  State<AuthHelpDisclosure> createState() => _AuthHelpDisclosureState();
}

class _AuthHelpDisclosureState extends State<AuthHelpDisclosure> {
  var _expanded = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: true,
          expanded: _expanded,
          child: InkWell(
            key: const ValueKey('auth-help-disclosure'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Get help',
                    style: TextStyle(
                      color: context.tobyColors.primaryText,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.extraSmall),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: context.tobyColors.secondaryText,
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          alignment: Alignment.topCenter,
          child: _expanded
              ? Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.small),
                  child: Text(
                    widget.message,
                    style: TextStyle(
                      color: context.tobyColors.secondaryText,
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}
