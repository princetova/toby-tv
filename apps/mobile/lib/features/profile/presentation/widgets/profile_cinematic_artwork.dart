import 'package:flutter/material.dart';

class ProfileCinematicArtwork extends StatelessWidget {
  const ProfileCinematicArtwork({
    this.size = 320,
    this.glowStrength = 1,
    super.key,
  });

  static const assetPath = 'assets/images/auth/profile_education_cube.png';

  final double size;
  final double glowStrength;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'TOBY TV blue cube artwork',
    child: ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Container(
              width: size * 0.78,
              height: size * 0.78,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    Color.fromRGBO(19, 126, 255, 0.24 * glowStrength),
                    Color.fromRGBO(24, 49, 159, 0.11 * glowStrength),
                    Colors.transparent,
                  ],
                  stops: const [0, 0.54, 1],
                ),
                boxShadow: [
                  BoxShadow(
                    color: Color.fromRGBO(23, 92, 255, 0.25 * glowStrength),
                    blurRadius: size * 0.2,
                    spreadRadius: size * 0.015,
                  ),
                ],
              ),
            ),
            Image.asset(
              assetPath,
              key: const ValueKey(assetPath),
              width: size,
              height: size,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
            ),
          ],
        ),
      ),
    ),
  );
}
