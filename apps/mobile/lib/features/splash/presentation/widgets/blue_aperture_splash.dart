import 'package:flutter/material.dart';

import '../../splash_timeline.dart';

/// The complete Blue Aperture composition, driven only by the root timeline.
class BlueApertureSplash extends StatelessWidget {
  const BlueApertureSplash({
    required this.timeline,
    required this.reducedMotion,
    super.key,
  });

  final Animation<double> timeline;
  final bool reducedMotion;

  static const _background = Color(0xFF010309);
  static const _sapphire = Color(0xFF0753C7);
  static const _electricBlue = Color(0xFF2DAAF2);
  static const _silver = Color(0xFFF1F5F8);
  static const _glyphs = ['T', 'O', 'B', 'Y', 'T', 'V'];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        return AnimatedBuilder(
          animation: timeline,
          builder: (context, _) {
            final value = timeline.value.clamp(0.0, 1.0);
            final blades = reducedMotion ? 0.0 : SplashTimeline.bladesAt(value);
            final bladeVisibility = reducedMotion
                ? 0.0
                : blades *
                      (1 -
                          SplashTimeline.phase(
                            value,
                            SplashTimeline.apertureStart,
                            SplashTimeline.apertureWide,
                            Curves.easeInCubic,
                          ));
            final apertureIgnition = reducedMotion
                ? SplashTimeline.phase(value, .08, .28, Curves.easeOutCubic)
                : SplashTimeline.apertureIgnitionAt(value);
            final apertureWidth = reducedMotion
                ? apertureIgnition *
                      (1 -
                          SplashTimeline.phase(
                            value,
                            .38,
                            .64,
                            Curves.easeInOutCubic,
                          ))
                : SplashTimeline.apertureWidthAt(value);
            final apertureOpacity = reducedMotion
                ? apertureIgnition *
                      (1 -
                          SplashTimeline.phase(
                            value,
                            .46,
                            .70,
                            Curves.easeInCubic,
                          ))
                : SplashTimeline.apertureOpacityAt(value);
            final signatureTravel = reducedMotion
                ? 0.0
                : SplashTimeline.signatureTravelAt(value);
            final signatureContraction = reducedMotion
                ? 1.0
                : SplashTimeline.signatureContractionAt(value);

            return Stack(
              key: ValueKey(
                reducedMotion
                    ? 'splash-screen-reduced-motion'
                    : 'splash-screen',
              ),
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: _background),
                if (bladeVisibility > 0)
                  ..._buildBlades(size, blades, bladeVisibility),
                if (apertureOpacity > 0)
                  _BlueAperture(
                    ignition: apertureIgnition,
                    widthProgress: apertureWidth,
                    opacity: apertureOpacity,
                  ),
                _BlueWordmark(value: value, reducedMotion: reducedMotion),
                if (signatureTravel > 0 && signatureContraction < 1)
                  _SignatureLine(
                    travel: signatureTravel,
                    contraction: signatureContraction,
                  ),
              ],
            );
          },
        );
      },
    );
  }

  List<Widget> _buildBlades(Size size, double progress, double opacity) {
    final length = (size.shortestSide * .30).clamp(82.0, 144.0).toDouble();
    const specs = <_BladeSpec>[
      _BladeSpec(-.18, .10, -.17, -.052, .56, false),
      _BladeSpec(1.18, .12, .17, -.052, -.56, true),
      _BladeSpec(-.18, .90, -.17, .052, -.56, false),
      _BladeSpec(1.18, .88, .17, .052, .56, true),
    ];

    return [
      for (var index = 0; index < specs.length; index++)
        _LightBlade(
          key: ValueKey('splash-light-blade-$index'),
          spec: specs[index],
          size: size,
          length: length,
          progress: progress,
          opacity: opacity,
        ),
    ];
  }
}

class _LightBlade extends StatelessWidget {
  const _LightBlade({
    required this.spec,
    required this.size,
    required this.length,
    required this.progress,
    required this.opacity,
    super.key,
  });

  final _BladeSpec spec;
  final Size size;
  final double length;
  final double progress;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final start = Offset(size.width * spec.startX, size.height * spec.startY);
    final finish = Offset(
      (size.width * .5) + (size.width * spec.finishX),
      (size.height * .5) + (size.height * spec.finishY),
    );
    final center = Offset.lerp(start, finish, progress)!;
    final bladeOpacity = ((.18 + (.82 * progress)) * opacity).clamp(0.0, 1.0);
    final colors = spec.reverse
        ? const [
            Colors.transparent,
            BlueApertureSplash._sapphire,
            BlueApertureSplash._electricBlue,
          ]
        : const [
            BlueApertureSplash._electricBlue,
            BlueApertureSplash._sapphire,
            Colors.transparent,
          ];

    return Positioned(
      left: center.dx - (length / 2),
      top: center.dy - .75,
      width: length,
      height: 1.5,
      child: Opacity(
        opacity: bladeOpacity,
        child: Transform.rotate(
          angle: spec.angle,
          child: DecoratedBox(
            key: const ValueKey('splash-light-blades'),
            decoration: BoxDecoration(gradient: LinearGradient(colors: colors)),
          ),
        ),
      ),
    );
  }
}

class _BlueAperture extends StatelessWidget {
  const _BlueAperture({
    required this.ignition,
    required this.widthProgress,
    required this.opacity,
  });

  final double ignition;
  final double widthProgress;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final slitWidth = 12 + (176 * widthProgress);
    final diamondSize = 7 + (7 * ignition);
    return Center(
      child: Opacity(
        opacity: opacity,
        child: SizedBox(
          key: const ValueKey('splash-blue-aperture'),
          width: 210,
          height: 34,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              SizedBox(
                width: slitWidth,
                height: 10,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x000753C7),
                        Color(0x332DAAF2),
                        Color(0x000753C7),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: slitWidth,
                height: 1.2,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color(0x000753C7),
                        BlueApertureSplash._sapphire,
                        BlueApertureSplash._electricBlue,
                        BlueApertureSplash._sapphire,
                        Color(0x000753C7),
                      ],
                      stops: [0, .22, .5, .78, 1],
                    ),
                  ),
                ),
              ),
              Transform.rotate(
                angle: .785398,
                child: Container(
                  width: diamondSize,
                  height: diamondSize,
                  decoration: BoxDecoration(
                    color: const Color(0xFF061A42),
                    border: Border.all(
                      color: BlueApertureSplash._electricBlue,
                      width: .8,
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

class _BlueWordmark extends StatelessWidget {
  const _BlueWordmark({required this.value, required this.reducedMotion});

  final double value;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    final handoff = reducedMotion
        ? SplashTimeline.phase(value, .88, 1, Curves.easeInCubic)
        : SplashTimeline.handoffAt(value);
    final reducedProgress = SplashTimeline.phase(
      value,
      .24,
      .62,
      Curves.easeOutCubic,
    );
    final hasStarted = reducedMotion
        ? reducedProgress > 0
        : value >= SplashTimeline.wordmarkStart;
    if (!hasStarted || handoff >= 1) return const SizedBox.shrink();

    return Center(
      child: Transform.translate(
        offset: const Offset(0, -4),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            key: const ValueKey('splash-wordmark'),
            mainAxisSize: MainAxisSize.min,
            children: [
              for (
                var index = 0;
                index < BlueApertureSplash._glyphs.length;
                index++
              ) ...[
                if (index == 4) const SizedBox(width: 14),
                _ApertureGlyph(
                  glyph: BlueApertureSplash._glyphs[index],
                  index: index,
                  progress: reducedMotion
                      ? reducedProgress
                      : SplashTimeline.wordmarkGlyphProgressAt(value, index),
                  started:
                      reducedMotion ||
                      value >= SplashTimeline.wordmarkGlyphStartAt(index),
                  handoff: handoff,
                ),
                if (index != BlueApertureSplash._glyphs.length - 1 &&
                    index != 3)
                  const SizedBox(width: 6),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ApertureGlyph extends StatelessWidget {
  const _ApertureGlyph({
    required this.glyph,
    required this.index,
    required this.progress,
    required this.started,
    required this.handoff,
  });

  final String glyph;
  final int index;
  final double progress;
  final bool started;
  final double handoff;

  @override
  Widget build(BuildContext context) {
    final opacity = started ? (.26 + (.74 * progress)) * (1 - handoff) : 0.0;
    final scaleY = .74 + (.26 * progress);
    final spreadDirection = index < 3 ? -1.0 : 1.0;
    final spread = spreadDirection * (1 - progress) * 4;
    final color = Color.lerp(
      BlueApertureSplash._sapphire,
      BlueApertureSplash._silver,
      progress,
    )!;

    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(spread, 0),
        child: Transform.scale(
          scaleY: scaleY,
          child: Text(
            glyph,
            key: ValueKey('splash-wordmark-glyph-$index'),
            style: TextStyle(
              color: color,
              fontSize: 34,
              fontWeight: FontWeight.w600,
              height: 1,
            ),
          ),
        ),
      ),
    );
  }
}

class _SignatureLine extends StatelessWidget {
  const _SignatureLine({required this.travel, required this.contraction});

  final double travel;
  final double contraction;

  @override
  Widget build(BuildContext context) {
    final scaleX = (travel * (1 - contraction)).clamp(0.0, 1.0);
    return Center(
      child: Transform.translate(
        offset: Offset((-22 * (1 - travel)), 35),
        child: Transform.scale(
          alignment: Alignment.center,
          scaleX: scaleX,
          child: const SizedBox(
            key: ValueKey('splash-signature-line'),
            width: 96,
            height: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0x000753C7),
                    BlueApertureSplash._electricBlue,
                    Color(0x000753C7),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BladeSpec {
  const _BladeSpec(
    this.startX,
    this.startY,
    this.finishX,
    this.finishY,
    this.angle,
    this.reverse,
  );

  final double startX;
  final double startY;
  final double finishX;
  final double finishY;
  final double angle;
  final bool reverse;
}
