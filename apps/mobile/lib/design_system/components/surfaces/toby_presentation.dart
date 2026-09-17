import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';

/// Local presentation treatment for secondary viewer and management routes.
/// Does not alter the application theme, brand accent, providers or navigation.
class TobyPresentation extends StatefulWidget {
  const TobyPresentation({required this.builder, super.key});

  final WidgetBuilder builder;

  @override
  State<TobyPresentation> createState() => _TobyPresentationState();
}

class _TobyPresentationState extends State<TobyPresentation> {
  ThemeData? _base;
  ThemeData? _local;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final base = Theme.of(context);
    if (identical(base, _base)) return;
    _base = base;
    final dark = base.brightness == Brightness.dark;
    final colors = context.tobyColors;
    final local = dark
        ? colors.copyWith(
            pageBackground: const Color(0xFF03060A),
            layeredSurface: const Color(0xFF0C1016),
            elevatedSurface: const Color(0xFF151A21),
            infoSurface: const Color(0xFF0C1520),
          )
        : colors;
    _local = base.copyWith(
      scaffoldBackgroundColor: local.pageBackground,
      appBarTheme: base.appBarTheme.copyWith(
        backgroundColor: local.pageBackground,
        surfaceTintColor: Colors.transparent,
      ),
      extensions: [
        for (final extension in base.extensions.values)
          if (extension is! TobySemanticColors) extension,
        local,
      ],
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        fillColor: local.elevatedSurface,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: _local!,
    child: Builder(builder: widget.builder),
  );
}

class TobySectionIntro extends StatelessWidget {
  const TobySectionIntro({
    required this.eyebrow,
    required this.title,
    this.description,
    super.key,
  });

  final String eyebrow;
  final String title;
  final String? description;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          eyebrow.toUpperCase(),
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.primary,
            letterSpacing: 1.8,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        if (description != null) ...[
          const SizedBox(height: 8),
          Text(
            description!,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: context.tobyColors.secondaryText,
            ),
          ),
        ],
      ],
    ),
  );
}
