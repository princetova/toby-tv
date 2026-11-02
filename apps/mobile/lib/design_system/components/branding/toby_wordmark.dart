import 'package:flutter/material.dart';

/// The full TOBY TV name for wordmark contexts such as share cards and
/// catalogue artwork fallbacks. It intentionally remains a wordmark rather
/// than substituting the large metallic monogram everywhere.
class TobyWordmark extends StatelessWidget {
  const TobyWordmark({
    this.width = 112,
    this.alignment = Alignment.centerLeft,
    this.color,
    super.key,
  });

  final double width;
  final Alignment alignment;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final fontSize = (width * 0.235).clamp(14.0, 42.0);
    return Semantics(
      image: true,
      label: 'TOBY TV',
      child: ExcludeSemantics(
        child: SizedBox(
          key: const ValueKey('toby-wordmark'),
          width: width,
          child: Align(
            alignment: alignment,
            child: Text(
              'TOBY TV',
              style: TextStyle(
                color: color ?? Theme.of(context).colorScheme.primary,
                fontSize: fontSize,
                fontWeight: FontWeight.w900,
                letterSpacing: fontSize * 0.055,
                height: 1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The supplied metallic T for compact application-mark contexts only.
class TobyMonogram extends StatelessWidget {
  const TobyMonogram({this.size = 54, super.key});

  static const assetPath = 'assets/branding/toby_tv_monogram2.png';

  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'TOBY TV',
    child: ExcludeSemantics(
      child: SizedBox.square(
        key: const ValueKey('toby-monogram'),
        dimension: size,
        child: Image.asset(
          assetPath,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
        ),
      ),
    ),
  );
}
