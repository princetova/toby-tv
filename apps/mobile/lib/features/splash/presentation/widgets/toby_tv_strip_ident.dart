import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_colors.dart';
import '../../splash_timeline.dart';

/// Dissolves the fixed metallic T asset into a fixed set of light filaments.
///
/// This deliberately contains no image-pixel inspection. The monogram is a
/// shipped brand asset, so its 96 seed positions are compile-time data rather
/// than work performed on every cold start.
class TobyTvStripIdent extends StatefulWidget {
  const TobyTvStripIdent({
    required this.timeline,
    this.cinematicLayer,
    this.reducedMotion = false,
    super.key,
  });

  static const assetPath = 'assets/branding/toby_tv_monogram2.png';
  static const filamentCount = 96;

  final Animation<double> timeline;
  final Widget? cinematicLayer;
  final bool reducedMotion;

  @override
  State<TobyTvStripIdent> createState() => _TobyTvStripIdentState();
}

class _TobyTvStripIdentState extends State<TobyTvStripIdent> {
  ImageStream? _imageStream;
  ImageStreamListener? _imageListener;
  ui.Image? _logo;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextStream = const AssetImage(
      TobyTvStripIdent.assetPath,
    ).resolve(createLocalImageConfiguration(context));
    if (_imageStream?.key == nextStream.key) return;
    if (_imageStream != null && _imageListener != null) {
      _imageStream!.removeListener(_imageListener!);
    }
    _imageStream = nextStream;
    _imageListener = ImageStreamListener((imageInfo, _) {
      if (mounted) setState(() => _logo = imageInfo.image);
    });
    nextStream.addListener(_imageListener!);
  }

  @override
  void dispose() {
    if (_imageStream != null && _imageListener != null) {
      _imageStream!.removeListener(_imageListener!);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      key: ValueKey(
        widget.reducedMotion ? 'splash-screen-reduced-motion' : 'splash-screen',
      ),
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: AppColors.splashBackground),
        if (widget.cinematicLayer case final layer?)
          Positioned.fill(child: layer),
        RepaintBoundary(
          child: CustomPaint(
            key: const ValueKey('splash-metallic-t-filament-ident'),
            painter: _TobyTvFilamentPainter(
              logo: _logo,
              timeline: widget.timeline,
              reducedMotion: widget.reducedMotion,
            ),
          ),
        ),
      ],
    );
  }
}

class _TobyTvFilamentPainter extends CustomPainter {
  _TobyTvFilamentPainter({
    required this.logo,
    required this.timeline,
    required this.reducedMotion,
  }) : super(repaint: timeline);

  final ui.Image? logo;
  final Animation<double> timeline;
  final bool reducedMotion;

  // Retained for this painter's lifetime; a paint frame only mutates colour.
  final Paint _imagePaint = Paint()..filterQuality = FilterQuality.high;
  final Paint _linePaint = Paint()..style = PaintingStyle.fill;
  final Paint _bloomPaint = Paint()
    ..style = PaintingStyle.fill
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, 7);
  final Paint _corePaint = Paint()..style = PaintingStyle.fill;

  static const _palette = <Color>[
    Color(0xFF0879D8),
    Color(0xFF0A82E9),
    Color(0xFF31BFFF),
    Color(0xFF78E7FF),
  ];

  static const _profiles = <_FilamentProfile>[
    _FilamentProfile(
      width: .8,
      extent: .11,
      delay: 0,
      target: -.78,
      depth: .26,
      energy: .72,
    ),
    _FilamentProfile(
      width: 1.1,
      extent: .15,
      delay: .03,
      target: -.32,
      depth: .46,
      energy: .82,
    ),
    _FilamentProfile(
      width: .9,
      extent: .19,
      delay: .07,
      target: .24,
      depth: .64,
      energy: .78,
    ),
    _FilamentProfile(
      width: 1.4,
      extent: .23,
      delay: .11,
      target: .72,
      depth: .82,
      energy: .93,
    ),
    _FilamentProfile(
      width: 1.8,
      extent: .27,
      delay: .14,
      target: -.91,
      depth: .97,
      energy: .98,
    ),
    _FilamentProfile(
      width: 1.2,
      extent: .17,
      delay: .16,
      target: .91,
      depth: .70,
      energy: .88,
    ),
    _FilamentProfile(
      width: 1.8,
      extent: .27,
      delay: .14,
      target: -.91,
      depth: .97,
      energy: .98,
      bloom: true,
    ),
  ];

  // Generated once for toby_tv_monogram2.png: 48 top-arm and 48 stem seeds.
  static const _filaments = <_FilamentSeed>[
    _FilamentSeed(-.45, -.32, 0),
    _FilamentSeed(-.39, -.32, 1),
    _FilamentSeed(-.33, -.32, 2),
    _FilamentSeed(-.27, -.32, 3),
    _FilamentSeed(-.21, -.32, 6),
    _FilamentSeed(-.15, -.32, 5),
    _FilamentSeed(-.09, -.32, 0),
    _FilamentSeed(-.03, -.32, 1),
    _FilamentSeed(.03, -.32, 2),
    _FilamentSeed(.09, -.32, 3),
    _FilamentSeed(.15, -.32, 4),
    _FilamentSeed(.21, -.32, 5),
    _FilamentSeed(.27, -.32, 0),
    _FilamentSeed(.33, -.32, 1),
    _FilamentSeed(.39, -.32, 2),
    _FilamentSeed(.45, -.32, 3),
    _FilamentSeed(-.45, -.26, 4),
    _FilamentSeed(-.39, -.26, 5),
    _FilamentSeed(-.33, -.26, 0),
    _FilamentSeed(-.27, -.26, 1),
    _FilamentSeed(-.21, -.26, 2),
    _FilamentSeed(-.15, -.26, 3),
    _FilamentSeed(-.09, -.26, 4),
    _FilamentSeed(-.03, -.26, 5),
    _FilamentSeed(.03, -.26, 0),
    _FilamentSeed(.09, -.26, 1),
    _FilamentSeed(.15, -.26, 2),
    _FilamentSeed(.21, -.26, 3),
    _FilamentSeed(.27, -.26, 6),
    _FilamentSeed(.33, -.26, 5),
    _FilamentSeed(.39, -.26, 0),
    _FilamentSeed(.45, -.26, 1),
    _FilamentSeed(-.45, -.20, 2),
    _FilamentSeed(-.39, -.20, 3),
    _FilamentSeed(-.33, -.20, 6),
    _FilamentSeed(-.27, -.20, 5),
    _FilamentSeed(-.21, -.20, 0),
    _FilamentSeed(-.15, -.20, 1),
    _FilamentSeed(-.09, -.20, 2),
    _FilamentSeed(-.03, -.20, 3),
    _FilamentSeed(.03, -.20, 4),
    _FilamentSeed(.09, -.20, 5),
    _FilamentSeed(.15, -.20, 0),
    _FilamentSeed(.21, -.20, 1),
    _FilamentSeed(.27, -.20, 2),
    _FilamentSeed(.33, -.20, 3),
    _FilamentSeed(.39, -.20, 4),
    _FilamentSeed(.45, -.20, 5),
    _FilamentSeed(-.10, -.11, 0),
    _FilamentSeed(-.06, -.11, 1),
    _FilamentSeed(-.02, -.11, 2),
    _FilamentSeed(.02, -.11, 3),
    _FilamentSeed(.06, -.11, 4),
    _FilamentSeed(.10, -.11, 5),
    _FilamentSeed(-.10, -.02, 0),
    _FilamentSeed(-.06, -.02, 1),
    _FilamentSeed(-.02, -.02, 2),
    _FilamentSeed(.02, -.02, 3),
    _FilamentSeed(.06, -.02, 4),
    _FilamentSeed(.10, -.02, 5),
    _FilamentSeed(-.10, .07, 0),
    _FilamentSeed(-.06, .07, 1),
    _FilamentSeed(-.02, .07, 2),
    _FilamentSeed(.02, .07, 3),
    _FilamentSeed(.06, .07, 4),
    _FilamentSeed(.10, .07, 5),
    _FilamentSeed(-.10, .16, 0),
    _FilamentSeed(-.06, .16, 1),
    _FilamentSeed(-.02, .16, 2),
    _FilamentSeed(.02, .16, 3),
    _FilamentSeed(.06, .16, 4),
    _FilamentSeed(.10, .16, 5),
    _FilamentSeed(-.10, .25, 0),
    _FilamentSeed(-.06, .25, 1),
    _FilamentSeed(-.02, .25, 2),
    _FilamentSeed(.02, .25, 3),
    _FilamentSeed(.06, .25, 4),
    _FilamentSeed(.10, .25, 5),
    _FilamentSeed(-.10, .34, 0),
    _FilamentSeed(-.06, .34, 1),
    _FilamentSeed(-.02, .34, 2),
    _FilamentSeed(.02, .34, 3),
    _FilamentSeed(.06, .34, 4),
    _FilamentSeed(.10, .34, 5),
    _FilamentSeed(-.10, .43, 0),
    _FilamentSeed(-.06, .43, 1),
    _FilamentSeed(-.02, .43, 2),
    _FilamentSeed(.02, .43, 3),
    _FilamentSeed(.06, .43, 6),
    _FilamentSeed(.10, .43, 5),
    _FilamentSeed(-.10, .52, 0),
    _FilamentSeed(-.06, .52, 1),
    _FilamentSeed(-.02, .52, 2),
    _FilamentSeed(.02, .52, 3),
    _FilamentSeed(.06, .52, 4),
    _FilamentSeed(.10, .52, 5),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final image = logo;
    if (image == null) return;
    final value = timeline.value.clamp(0.0, 1.0);
    final entrance = reducedMotion
        ? SplashTimeline.phase(value, .08, .78, Curves.easeOutCubic)
        : SplashTimeline.logoEntranceAt(value);
    if (entrance <= 0) return;
    final birth = reducedMotion ? 0.0 : SplashTimeline.filamentBirthAt(value);
    final dissolution = reducedMotion
        ? 0.0
        : SplashTimeline.dissolutionAt(value);
    final convergence = reducedMotion
        ? 0.0
        : SplashTimeline.centralBundleAt(value);
    final expansion = reducedMotion ? 0.0 : SplashTimeline.expansionAt(value);
    final videoBlend = reducedMotion
        ? 0.0
        : SplashTimeline.videoOpacityAt(value);
    final handoff = reducedMotion ? 0.0 : SplashTimeline.handoffAt(value);
    final markWidth = (size.width * .255).clamp(94.0, 250.0);
    final markHeight = markWidth / (image.width / image.height);
    final centerX = size.width / 2;
    final centerY = size.height / 2;
    final solidOpacity =
        entrance * (1 - dissolution) * (1 - convergence) * (1 - handoff);
    if (solidOpacity > 0) {
      _imagePaint.color = Colors.white.withValues(alpha: solidOpacity);
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Rect.fromCenter(
          center: Offset(centerX, centerY),
          width: markWidth * (.94 + (entrance * .06)),
          height: markHeight * (.94 + (entrance * .06)),
        ),
        _imagePaint,
      );
    }
    if (birth <= 0) return;
    final coreOpacity =
        (.10 + (.30 * convergence) + (.16 * expansion)) *
        (1 - (videoBlend * .72)) *
        (1 - handoff);
    if (coreOpacity > 0) {
      _corePaint.color = AppColors.brandBlue.withValues(alpha: coreOpacity);
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(centerX, centerY),
          width: size.width * (.035 + (.095 * expansion)),
          height: size.height * (.17 + (.78 * expansion)),
        ),
        _corePaint,
      );
    }
    for (final seed in _filaments) {
      final profile = _profiles[seed.profile];
      final localBirth = ((birth - profile.delay) / (1 - profile.delay)).clamp(
        0.0,
        1.0,
      );
      if (localBirth <= 0) continue;
      final releaseOrder =
          ((seed.x + .5) * .38) + ((.5 - seed.y) * .29) + (seed.x.abs() * .24);
      final release = ((dissolution - (releaseOrder * .34)) / .66).clamp(
        0.0,
        1.0,
      );
      final staggeredExpansion =
          ((expansion - (profile.delay * .55)) / (1 - (profile.delay * .55)))
              .clamp(0.0, 1.0);
      final sourceX = centerX + (seed.x * markWidth);
      final sourceY = centerY + (seed.y * markHeight);
      final bundleX = sourceX + ((centerX - sourceX) * convergence);
      final finalX = centerX + (profile.target * size.width * .56);
      final x = bundleX + ((finalX - bundleX) * staggeredExpansion);
      final y = sourceY + ((centerY - sourceY) * convergence);
      final extent =
          (markHeight * profile.extent) +
          ((size.height * (.34 + (profile.depth * .82)) -
                  (markHeight * profile.extent)) *
              expansion);
      final width = profile.depth > .94
          ? 6 + (profile.energy * 4)
          : profile.depth > .70
          ? 1.5 + (profile.width * 1.45)
          : profile.width;
      final opacity =
          localBirth *
          (.32 + (.68 * release)) *
          (.48 + (profile.energy * .52)) *
          (1 - (videoBlend * .84)) *
          (1 - handoff);
      if (opacity <= 0) continue;
      final color = _palette[seed.profile % _palette.length];
      final line = Rect.fromCenter(
        center: Offset(x, y),
        width: width,
        height: extent,
      );
      if (profile.bloom) {
        _bloomPaint.color = color.withValues(alpha: opacity * .12);
        canvas.drawRect(line.inflate(width * 1.4), _bloomPaint);
      }
      _linePaint.color = color.withValues(alpha: opacity);
      canvas.drawRect(line, _linePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _TobyTvFilamentPainter oldDelegate) =>
      oldDelegate.logo != logo || oldDelegate.reducedMotion != reducedMotion;
}

class _FilamentSeed {
  const _FilamentSeed(this.x, this.y, this.profile);
  final double x;
  final double y;
  final int profile;
}

class _FilamentProfile {
  const _FilamentProfile({
    required this.width,
    required this.extent,
    required this.delay,
    required this.target,
    required this.depth,
    required this.energy,
    this.bloom = false,
  });
  final double width;
  final double extent;
  final double delay;
  final double target;
  final double depth;
  final double energy;
  final bool bloom;
}
