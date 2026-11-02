import 'package:flutter/material.dart';

import '../../../design_system/components/branding/toby_wordmark.dart';
import '../../catalogue/domain/catalogue_models.dart';
import '../domain/movie_share_card_models.dart';

const shareCardLogicalSize = Size(540, 675);
const shareCardPixelRatio = 2.0;
const shareCardPixelSize = Size(1080, 1350);

class MovieShareCard extends StatelessWidget {
  const MovieShareCard({
    required this.title,
    required this.variant,
    this.artwork,
    this.metadataOverride,
    super.key,
  });

  final CatalogueTitle title;
  final MovieShareVariant variant;
  final ImageProvider? artwork;
  final String? metadataOverride;

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: shareCardLogicalSize,
    child: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF02050B), Color(0xFF061A37), Color(0xFF020713)],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (artwork != null)
            Image(
              key: const ValueKey('share-card-artwork'),
              image: artwork!,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              filterQuality: FilterQuality.high,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            )
          else
            const _ArtworkFallback(),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x18000000),
                  Color(0x4D020713),
                  Color(0xFA02050B),
                ],
                stops: [0, 0.48, 0.82],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(42, 40, 42, 42),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const TobyWordmark(width: 112, color: Colors.white),
                const Spacer(),
                Text(
                  variant.headline.toUpperCase(),
                  key: const ValueKey('share-card-headline'),
                  style: const TextStyle(
                    color: Color(0xFF78C9FF),
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2.2,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  title.title,
                  key: const ValueKey('share-card-title'),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 48,
                    height: 0.98,
                    fontWeight: FontWeight.w900,
                    shadows: [Shadow(color: Colors.black, blurRadius: 18)],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  metadataOverride ?? _metadata(title),
                  key: const ValueKey('share-card-metadata'),
                  style: const TextStyle(
                    color: Color(0xFFD5E5F4),
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  static String _metadata(CatalogueTitle title) => [
    '${title.releaseYear}',
    if (title.genres.isNotEmpty) title.genres.first.name,
  ].join('  •  ');
}

class _ArtworkFallback extends StatelessWidget {
  const _ArtworkFallback();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    key: ValueKey('share-card-artwork-fallback'),
    decoration: BoxDecoration(
      gradient: RadialGradient(
        center: Alignment(0.2, -0.35),
        radius: 1.15,
        colors: [Color(0xFF0A6694), Color(0xFF061A37), Color(0xFF02050B)],
      ),
    ),
    child: Center(
      child: Opacity(
        opacity: 0.34,
        child: TobyWordmark(width: 240, color: Colors.white),
      ),
    ),
  );
}
