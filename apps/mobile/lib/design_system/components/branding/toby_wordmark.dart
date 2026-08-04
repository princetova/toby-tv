import 'package:flutter/material.dart';

class TobyWordmark extends StatelessWidget {
  const TobyWordmark({
    this.width = 112,
    this.alignment = Alignment.centerLeft,
    this.color,
    super.key,
  });

  static const assetPath = 'assets/images/splash/toby_tv_wordmark.png';
  static const aspectRatio = 345 / 181;

  final double width;
  final Alignment alignment;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: 'TOBY TV',
      child: ExcludeSemantics(
        child: SizedBox(
          key: const ValueKey('toby-wordmark'),
          width: width,
          child: AspectRatio(
            aspectRatio: aspectRatio,
            child: Image.asset(
              assetPath,
              key: const ValueKey(assetPath),
              alignment: alignment,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
              color: color,
              colorBlendMode: color == null ? null : BlendMode.srcIn,
            ),
          ),
        ),
      ),
    );
  }
}
