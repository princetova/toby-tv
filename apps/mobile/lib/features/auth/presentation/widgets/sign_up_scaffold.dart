import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../design_system/tokens/app_spacing.dart';

class SignUpScaffold extends StatelessWidget {
  const SignUpScaffold({
    required this.title,
    required this.onBack,
    required this.child,
    super.key,
  });

  final String title;
  final VoidCallback onBack;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        key: const ValueKey('sign-up-scaffold'),
        resizeToAvoidBottomInset: true,
        backgroundColor: context.tobyColors.pageBackground,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1186F0), Color(0xFF303078)],
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxHeight < 650;
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: Padding(
                      padding: EdgeInsets.only(top: compact ? 16 : 36),
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(34),
                        ),
                        child: ColoredBox(
                          color: context.tobyColors.pageBackground,
                          child: Material(
                            color: Colors.transparent,
                            child: Column(
                              children: [
                                _SignUpHeader(title: title, onBack: onBack),
                                Expanded(
                                  child: SingleChildScrollView(
                                    key: const ValueKey('sign-up-scroll-view'),
                                    keyboardDismissBehavior:
                                        ScrollViewKeyboardDismissBehavior
                                            .onDrag,
                                    padding: EdgeInsets.fromLTRB(
                                      AppSpacing.screenHorizontal,
                                      compact ? AppSpacing.medium : 20,
                                      AppSpacing.screenHorizontal,
                                      AppSpacing.large + bottomInset,
                                    ),
                                    child: AutofillGroup(child: child),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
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

class _SignUpHeader extends StatelessWidget {
  const _SignUpHeader({required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.tobyColors.outline)),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              tooltip: 'Back',
              onPressed: onBack,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              icon: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: context.tobyColors.primaryText,
                size: 23,
              ),
            ),
          ),
          Center(
            child: Semantics(
              header: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 64),
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: context.tobyColors.primaryText,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
