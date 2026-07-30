import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../splash_assets.dart';
import '../../splash_timeline.dart';

class SplashBrushSequence extends StatelessWidget {
  const SplashBrushSequence({
    required this.timelineValue,
    required this.viewport,
    super.key,
  });

  final double timelineValue;
  final Size viewport;

  @override
  Widget build(BuildContext context) {
    final shortestSide = math.min(viewport.width, viewport.height);
    final brushSize = (shortestSide * 0.56).clamp(168.0, 236.0);

    return Positioned.fill(
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: Stack(
            children: [
              for (var index = 0; index < SplashAssets.brushes.length; index++)
                Align(
                  alignment:
                      SplashTimeline.stageConfigurations[index].brushAlignment,
                  child: Opacity(
                    key: ValueKey('splash-brush-opacity-$index'),
                    opacity: SplashTimeline.brushOpacityAt(
                      timelineValue,
                      index,
                    ),
                    child: Transform.scale(
                      scale: SplashTimeline.brushScaleAt(timelineValue, index),
                      child: SizedBox.square(
                        dimension: brushSize,
                        child: Image.asset(
                          SplashAssets.brushes[index],
                          key: ValueKey(SplashAssets.brushes[index]),
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.high,
                          gaplessPlayback: true,
                        ),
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
