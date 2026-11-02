import 'package:flutter/material.dart';

import '../../../../design_system/components/branding/toby_wordmark.dart';

enum CatalogueArtworkVariant {
  poster(2 / 3),
  backdrop(16 / 9);

  const CatalogueArtworkVariant(this.aspectRatio);

  final double aspectRatio;
}

class CatalogueArtwork extends StatelessWidget {
  const CatalogueArtwork({
    required this.reference,
    this.variant = CatalogueArtworkVariant.poster,
    this.borderRadius = 0,
    this.cropIndex = 0,
    this.fallback,
    this.expiresAt,
    this.onRetry,
    super.key,
  });

  final String? reference;
  final CatalogueArtworkVariant variant;
  final double borderRadius;
  final int cropIndex;
  final Widget? fallback;
  final DateTime? expiresAt;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final expired = expiresAt?.isBefore(DateTime.now()) ?? false;
    final uri = expired ? null : resolvedHttpsArtworkUri(reference);
    final retry = onRetry ?? CatalogueArtworkRefreshScope.maybeOf(context);
    final palette = catalogueArtworkPalette(variant: variant, seed: cropIndex);
    final alignments = switch (variant) {
      CatalogueArtworkVariant.poster => const [-0.28, 0.0, 0.28],
      CatalogueArtworkVariant.backdrop => const [-0.16, 0.0, 0.16],
    };
    final alignment = Alignment(
      alignments[cropIndex.abs() % alignments.length],
      variant == CatalogueArtworkVariant.poster ? -0.08 : 0,
    );

    Widget fallbackFrame({required bool loading}) => Stack(
      key: ValueKey(
        loading ? 'catalogue-artwork-loading' : 'catalogue-artwork-fallback',
      ),
      fit: StackFit.expand,
      children: [
        fallback ?? _BrandedArtworkFallback(palette: palette),
        if (loading)
          const Center(
            child: SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(
                key: ValueKey('catalogue-artwork-progress'),
                strokeWidth: 2,
                color: Colors.white70,
              ),
            ),
          ),
        if (!loading && retry != null)
          Align(
            alignment: Alignment.bottomRight,
            child: IconButton(
              key: const ValueKey('catalogue-artwork-retry'),
              tooltip: 'Reload artwork',
              onPressed: retry,
              icon: const Icon(Icons.refresh_rounded),
              color: Colors.white,
              style: IconButton.styleFrom(
                backgroundColor: Colors.black54,
                minimumSize: const Size.square(36),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
      ],
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final decodeSize = catalogueArtworkDecodeSize(
            constraints,
            MediaQuery.devicePixelRatioOf(context),
          );
          final artwork = uri == null
              ? fallbackFrame(loading: false)
              : Image.network(
                  uri.toString(),
                  key: ValueKey('catalogue-artwork-network-${uri.toString()}'),
                  fit: BoxFit.cover,
                  alignment: alignment,
                  filterQuality: FilterQuality.high,
                  gaplessPlayback: true,
                  cacheWidth: decodeSize.width,
                  cacheHeight: decodeSize.height,
                  loadingBuilder: (context, child, progress) =>
                      progress == null ? child : fallbackFrame(loading: true),
                  errorBuilder: (_, _, _) => fallbackFrame(loading: false),
                );
          return Stack(
            fit: StackFit.expand,
            children: [
              artwork,
              if (cropIndex != 0)
                IgnorePointer(
                  child: ColoredBox(
                    color: palette[(cropIndex.abs() + 1) % palette.length]
                        .withValues(alpha: 0.06),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

({int? width, int? height}) catalogueArtworkDecodeSize(
  BoxConstraints constraints,
  double devicePixelRatio,
) {
  const maximumDecodeDimension = 2048;
  final safeRatio = devicePixelRatio.isFinite && devicePixelRatio > 0
      ? devicePixelRatio
      : 1.0;

  int? pixelsFor(double value) {
    if (!value.isFinite || value <= 0) return null;
    return (value * safeRatio).ceil().clamp(1, maximumDecodeDimension);
  }

  if (constraints.hasBoundedWidth) {
    return (width: pixelsFor(constraints.maxWidth), height: null);
  }

  if (constraints.hasBoundedHeight) {
    return (width: null, height: pixelsFor(constraints.maxHeight));
  }

  return (width: null, height: null);
}

class CatalogueArtworkRefreshScope extends InheritedWidget {
  const CatalogueArtworkRefreshScope({
    required this.onRetry,
    required super.child,
    super.key,
  });

  final VoidCallback onRetry;

  static VoidCallback? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<CatalogueArtworkRefreshScope>()
      ?.onRetry;

  @override
  bool updateShouldNotify(CatalogueArtworkRefreshScope oldWidget) =>
      onRetry != oldWidget.onRetry;
}

Uri? resolvedHttpsArtworkUri(String? reference) {
  final trimmed = reference?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.scheme != 'https' || !uri.hasAuthority) return null;
  return uri;
}

List<Color> catalogueArtworkPalette({
  required CatalogueArtworkVariant variant,
  int seed = 0,
}) {
  const palettes = [
    [Color(0xFF07577A), Color(0xFF061A37), Color(0xFF101026)],
    [Color(0xFF34226F), Color(0xFF21142F), Color(0xFF101018)],
    [Color(0xFF183D54), Color(0xFF13243B), Color(0xFF080A12)],
  ];
  final offset = variant == CatalogueArtworkVariant.poster ? 0 : 1;
  return palettes[(seed.abs() + offset) % palettes.length];
}

class _BrandedArtworkFallback extends StatelessWidget {
  const _BrandedArtworkFallback({required this.palette});

  final List<Color> palette;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: palette,
      ),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? (constraints.maxWidth * 0.46).clamp(34.0, 92.0)
            : 72.0;
        return Center(
          child: Opacity(
            opacity: 0.58,
            child: TobyWordmark(
              width: width,
              alignment: Alignment.center,
              color: Colors.white,
            ),
          ),
        );
      },
    ),
  );
}
