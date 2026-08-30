import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../design_system/components/branding/toby_wordmark.dart';
import '../../../../design_system/tokens/app_spacing.dart';

enum AuthScaffoldLayout { card, plain }

class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    required this.title,
    required this.subtitle,
    required this.child,
    this.onBack,
    this.layout = AuthScaffoldLayout.card,
    super.key,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final VoidCallback? onBack;
  final AuthScaffoldLayout layout;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: Theme.of(context).brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        key: const ValueKey('auth-theme-surface'),
        backgroundColor: context.tobyColors.pageBackground,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const _AuthGradient(),
            SafeArea(
              child: layout == AuthScaffoldLayout.card
                  ? _CardAuthContent(
                      title: title,
                      subtitle: subtitle,
                      onBack: onBack,
                      child: child,
                    )
                  : _PlainAuthContent(
                      title: title,
                      subtitle: subtitle,
                      onBack: onBack,
                      child: child,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AuthGradient extends StatelessWidget {
  const _AuthGradient();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = context.tobyColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomCenter,
          colors: isDark
              ? [
                  const Color(0xFF0D4F8F),
                  const Color(0xFF24245E),
                  colors.pageBackground,
                  colors.pageBackground,
                ]
              : [
                  Color.alphaBlend(
                    Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.16),
                    colors.pageBackground,
                  ),
                  colors.pageBackground,
                  colors.pageBackground,
                  colors.pageBackground,
                ],
          stops: const [0, 0.20, 0.52, 0.82],
        ),
      ),
    );
  }
}

class _PlainAuthContent extends StatelessWidget {
  const _PlainAuthContent({
    required this.title,
    required this.subtitle,
    required this.onBack,
    required this.child,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onBack;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compactHeight = constraints.maxHeight < 650;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenHorizontal,
            AppSpacing.small,
            AppSpacing.screenHorizontal,
            AppSpacing.large,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: AppSpacing.contentMaxWidth,
                minHeight:
                    (constraints.maxHeight -
                            AppSpacing.small -
                            AppSpacing.large)
                        .clamp(0, double.infinity),
              ),
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _AuthHeader(onBack: onBack, plain: true),
                    SizedBox(height: compactHeight ? 16 : 36),
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: TextStyle(
                          color: context.tobyColors.primaryText,
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          height: 1.12,
                          letterSpacing: -0.6,
                        ),
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.small),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: context.tobyColors.secondaryText,
                          fontSize: 16,
                          height: 1.4,
                        ),
                      ),
                    ],
                    SizedBox(height: compactHeight ? 24 : 28),
                    child,
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CardAuthContent extends StatelessWidget {
  const _CardAuthContent({
    required this.title,
    required this.subtitle,
    required this.onBack,
    required this.child,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onBack;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        8,
        AppSpacing.screenHorizontal,
        AppSpacing.large,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _AuthHeader(onBack: onBack),
              const SizedBox(height: 54),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(24, 30, 24, 32),
                decoration: BoxDecoration(
                  color: context.tobyColors.layeredSurface,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: context.tobyColors.outline),
                  boxShadow: [
                    BoxShadow(
                      color: Theme.of(
                        context,
                      ).colorScheme.shadow.withValues(alpha: 0.12),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: TextStyle(
                              color: context.tobyColors.primaryText,
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              height: 1.12,
                              letterSpacing: -0.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: context.tobyColors.secondaryText,
                            fontSize: 16,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 28),
                        child,
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AuthHeader extends StatelessWidget {
  const _AuthHeader({required this.onBack, this.plain = false});

  final VoidCallback? onBack;
  final bool plain;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: plain ? 68 : 56,
      child: plain
          ? Row(
              children: [
                SizedBox(
                  width: 44,
                  child: IconButton(
                    tooltip: 'Back',
                    onPressed: onBack,
                    padding: EdgeInsets.zero,
                    alignment: Alignment.centerLeft,
                    icon: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: context.tobyColors.primaryText,
                      size: 24,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.small),
                // The source PNG includes transparent padding; this renders a
                // visible wordmark approximately 96 logical pixels wide.
                const TobyWordmark(width: 128, color: Color(0xFF13A8FF)),
              ],
            )
          : Row(
              children: [
                if (onBack != null)
                  IconButton(
                    tooltip: 'Back',
                    onPressed: onBack,
                    icon: const Icon(Icons.arrow_back_rounded),
                  )
                else
                  const SizedBox(width: 48),
                Expanded(
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: context.tobyColors.glassSurface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: context.tobyColors.outline),
                      ),
                      child: const TobyWordmark(
                        width: 92,
                        alignment: Alignment.center,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
    );
  }
}
