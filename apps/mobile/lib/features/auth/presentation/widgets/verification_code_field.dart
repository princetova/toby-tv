import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../design_system/tokens/app_radius.dart';
import '../../../../design_system/tokens/app_spacing.dart';

class VerificationCodeField extends StatefulWidget {
  const VerificationCodeField({
    required this.controller,
    required this.validator,
    this.enabled = true,
    this.autofocus = false,
    this.onFieldSubmitted,
    super.key,
  });

  final TextEditingController controller;
  final String? Function(String?) validator;
  final bool enabled;
  final bool autofocus;
  final ValueChanged<String>? onFieldSubmitted;

  @override
  State<VerificationCodeField> createState() => _VerificationCodeFieldState();
}

class _VerificationCodeFieldState extends State<VerificationCodeField> {
  final _focusNode = FocusNode(debugLabel: 'verification-code');

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_refresh);
    widget.controller.addListener(_refresh);
  }

  @override
  void didUpdateWidget(VerificationCodeField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_refresh);
      widget.controller.addListener(_refresh);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_refresh);
    _focusNode
      ..removeListener(_refresh)
      ..dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormField<String>(
      initialValue: widget.controller.text,
      validator: (_) => widget.validator(widget.controller.text),
      builder: (field) {
        final code = widget.controller.text;
        final activeIndex = math.min(code.length, 5);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              container: true,
              textField: true,
              label: 'Six-digit verification code',
              value: '${code.length} of 6 digits entered',
              enabled: widget.enabled,
              onTap: widget.enabled ? _focusNode.requestFocus : null,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Stack(
                  children: [
                    ExcludeSemantics(
                      child: Row(
                        children: List.generate(6, (index) {
                          final digit = index < code.length ? code[index] : '';
                          return Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                right: index == 5 ? 0 : AppSpacing.small,
                              ),
                              child: _CodeDigitBox(
                                key: ValueKey('verification-code-digit-$index'),
                                digit: digit,
                                active:
                                    _focusNode.hasFocus && index == activeIndex,
                                hasError: field.hasError,
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                    Positioned.fill(
                      child: ExcludeSemantics(
                        child: Opacity(
                          opacity: 0.01,
                          child: TextField(
                            key: const ValueKey('verification-code-input'),
                            controller: widget.controller,
                            focusNode: _focusNode,
                            enabled: widget.enabled,
                            autofocus: widget.autofocus,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            autofillHints: const [AutofillHints.oneTimeCode],
                            maxLength: 6,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(6),
                            ],
                            autocorrect: false,
                            enableSuggestions: false,
                            enableInteractiveSelection: true,
                            cursorColor: Colors.transparent,
                            style: const TextStyle(color: Colors.transparent),
                            decoration: const InputDecoration(
                              counterText: '',
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                            ),
                            onChanged: field.didChange,
                            onSubmitted: widget.onFieldSubmitted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (field.errorText case final error?) ...[
              const SizedBox(height: AppSpacing.small),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(
                    color: context.tobyColors.error,
                    fontSize: 13,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _CodeDigitBox extends StatelessWidget {
  const _CodeDigitBox({
    required this.digit,
    required this.active,
    required this.hasError,
    super.key,
  });

  final String digit;
  final bool active;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    final borderColor = hasError
        ? context.tobyColors.error
        : active
        ? Theme.of(context).colorScheme.primary
        : context.tobyColors.outline;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      height: 64,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: context.tobyColors.elevatedSurface,
        borderRadius: BorderRadius.circular(AppRadius.small),
        border: Border.all(color: borderColor, width: active ? 1.5 : 1),
      ),
      child: digit.isNotEmpty
          ? FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                digit,
                style: TextStyle(
                  color: context.tobyColors.primaryText,
                  fontSize: 26,
                  fontWeight: FontWeight.w600,
                  height: 1,
                ),
              ),
            )
          : active
          ? Container(
              width: 2,
              height: 30,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                borderRadius: BorderRadius.circular(1),
              ),
            )
          : null,
    );
  }
}
