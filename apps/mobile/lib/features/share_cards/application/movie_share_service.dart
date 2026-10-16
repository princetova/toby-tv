import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../catalogue/domain/catalogue_models.dart';
import '../../catalogue/presentation/widgets/catalogue_artwork.dart';
import '../domain/movie_share_card_models.dart';
import '../presentation/movie_share_card.dart';
import 'movie_share_ports.dart';
import 'native_share_gateway.dart';
import 'share_card_file_store.dart';

abstract interface class MovieShareCardRenderer {
  Future<Uint8List> render(
    BuildContext context,
    CatalogueTitle title,
    MovieShareVariant variant,
  );
}

abstract interface class EpisodeShareCardRenderer {
  Future<Uint8List> renderEpisode(
    BuildContext context,
    EpisodeShareTarget target,
  );
}

class FlutterMovieShareCardRenderer
    implements MovieShareCardRenderer, EpisodeShareCardRenderer {
  const FlutterMovieShareCardRenderer();

  @override
  Future<Uint8List> render(
    BuildContext context,
    CatalogueTitle title,
    MovieShareVariant variant,
  ) async {
    final artwork = await _loadArtwork(context, [
      (title.posterRef, title.posterArtworkExpiresAt ?? title.artworkExpiresAt),
      (title.backdropRef, title.backdropArtworkExpiresAt ?? title.artworkExpiresAt),
    ]);
    return _render(context, title, variant, artwork);
  }

  @override
  Future<Uint8List> renderEpisode(
    BuildContext context,
    EpisodeShareTarget target,
  ) async {
    final artwork = await _loadArtwork(context, [
      (target.episode.artworkRef, target.episode.artworkExpiresAt),
      (
        target.series.backdropRef,
        target.series.backdropArtworkExpiresAt ?? target.series.artworkExpiresAt,
      ),
      (
        target.series.posterRef,
        target.series.posterArtworkExpiresAt ?? target.series.artworkExpiresAt,
      ),
    ]);
    return _render(
      context,
      target.series,
      MovieShareVariant.nowWatching,
      artwork,
      metadataOverride: target.episodeLabel,
    );
  }

  Future<Uint8List> _render(
    BuildContext context,
    CatalogueTitle title,
    MovieShareVariant variant,
    ImageProvider? artwork, {
    String? metadataOverride,
  }) async {
    if (!context.mounted) throw StateError('Share action was closed.');
    final boundaryKey = GlobalKey();
    final overlay = Overlay.of(context, rootOverlay: true);
    final entry = OverlayEntry(
      builder: (_) => Positioned.fill(
        child: IgnorePointer(
          child: Opacity(
            opacity: 0.01,
            child: OverflowBox(
              minWidth: shareCardLogicalSize.width,
              maxWidth: shareCardLogicalSize.width,
              minHeight: shareCardLogicalSize.height,
              maxHeight: shareCardLogicalSize.height,
              child: RepaintBoundary(
                key: boundaryKey,
                child: MovieShareCard(
                  title: title,
                  variant: variant,
                  artwork: artwork,
                  metadataOverride: metadataOverride,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(entry);
    try {
      await WidgetsBinding.instance.endOfFrame;
      await WidgetsBinding.instance.endOfFrame;
      final boundary = boundaryKey.currentContext?.findRenderObject();
      if (boundary is! RenderRepaintBoundary) {
        throw StateError('Share card could not be rendered.');
      }
      final image = await boundary.toImage(pixelRatio: shareCardPixelRatio);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) throw StateError('Share card encoding failed.');
        return data.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    } finally {
      entry.remove();
    }
  }

  Future<ImageProvider?> _loadArtwork(
    BuildContext context,
    List<(String?, DateTime?)> candidates,
  ) async {
    final now = DateTime.now();
    for (final candidate in candidates) {
      if (candidate.$2?.isBefore(now) ?? false) continue;
      final uri = resolvedHttpsArtworkUri(candidate.$1);
      if (uri == null) continue;
      final provider = NetworkImage(uri.toString());
      var failed = false;
      try {
        await precacheImage(
          provider,
          context,
          onError: (_, _) => failed = true,
        ).timeout(const Duration(seconds: 5));
      } on TimeoutException {
        failed = true;
      }
      if (!failed) return provider;
    }
    return null;
  }
}

class EpisodeShareService {
  EpisodeShareService({
    EpisodeShareCardRenderer? renderer,
    ShareCardFileStore? fileStore,
    NativeShareGateway? gateway,
  }) : _renderer = renderer ?? const FlutterMovieShareCardRenderer(),
       _fileStore = fileStore ?? createShareCardFileStore(),
       _gateway = gateway ?? const MethodChannelNativeShareGateway();

  final EpisodeShareCardRenderer _renderer;
  final ShareCardFileStore _fileStore;
  final NativeShareGateway _gateway;

  Future<void> share(BuildContext context, EpisodeShareTarget target) async {
    final bytes = await _renderer.renderEpisode(context, target);
    final path = await _fileStore.writeTemporaryPng(bytes);
    await _gateway.shareImage(path: path, text: episodeShareText(target));
  }
}

class MovieShareService {
  MovieShareService({
    MovieShareCardRenderer? renderer,
    ShareCardFileStore? fileStore,
    NativeShareGateway? gateway,
  }) : _renderer = renderer ?? const FlutterMovieShareCardRenderer(),
       _fileStore = fileStore ?? createShareCardFileStore(),
       _gateway = gateway ?? const MethodChannelNativeShareGateway();

  final MovieShareCardRenderer _renderer;
  final ShareCardFileStore _fileStore;
  final NativeShareGateway _gateway;

  Future<void> share(
    BuildContext context,
    CatalogueTitle title,
    MovieShareVariant variant,
  ) async {
    final bytes = await _renderer.render(context, title, variant);
    final path = await _fileStore.writeTemporaryPng(bytes);
    await _gateway.shareImage(path: path, text: movieShareText(title, variant));
  }
}

typedef MovieShareAction =
    Future<void> Function(
      BuildContext context,
      CatalogueTitle title,
      MovieShareVariant variant,
    );

Future<void> shareMovie(
  BuildContext context,
  CatalogueTitle title,
  MovieShareVariant variant,
) => MovieShareService().share(context, title, variant);

typedef EpisodeShareAction = Future<void> Function(
  BuildContext context,
  EpisodeShareTarget target,
);

Future<void> shareEpisode(BuildContext context, EpisodeShareTarget target) =>
    EpisodeShareService().share(context, target);
