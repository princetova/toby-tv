import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../domain/movie_ambient_palette.dart';

typedef MovieAmbientExtractor = Future<Color?> Function(Uri artworkUri);

class MovieAmbientResolver {
  MovieAmbientResolver({MovieAmbientExtractor? extractor, this.cacheLimit = 24})
    : assert(cacheLimit > 0),
      _extractor = extractor ?? _extractArtworkCandidate;

  final MovieAmbientExtractor _extractor;
  final int cacheLimit;
  final LinkedHashMap<String, Future<Color?>> _candidateCache =
      LinkedHashMap<String, Future<Color?>>();

  static final shared = MovieAmbientResolver();

  String artworkIdentity({String? backdropRef, String? posterRef}) {
    final backdrop = _safeArtworkUri(backdropRef)?.toString() ?? '';
    final poster = _safeArtworkUri(posterRef)?.toString() ?? '';
    return '$backdrop\n$poster';
  }

  Future<MovieAmbientPalette> resolve({
    required Brightness brightness,
    String? backdropRef,
    String? posterRef,
  }) async {
    final references = <Uri>[
      ?_safeArtworkUri(backdropRef),
      ?_safeArtworkUri(posterRef),
    ];
    for (final reference in references) {
      try {
        final candidate = await _candidateFor(reference);
        if (candidate != null) {
          return normalizeMovieAmbientPalette(candidate, brightness);
        }
      } catch (_) {
        // Artwork ambience is best-effort and never blocks title playback.
      }
    }
    return MovieAmbientPalette.fallback(brightness);
  }

  Future<Color?> _candidateFor(Uri reference) {
    final key = reference.toString();
    final cached = _candidateCache.remove(key);
    if (cached != null) {
      _candidateCache[key] = cached;
      return cached;
    }

    late final Future<Color?> pending;
    pending = _extractor(reference).catchError((Object error) {
      if (identical(_candidateCache[key], pending)) {
        _candidateCache.remove(key);
      }
      throw error;
    });
    _candidateCache[key] = pending;
    while (_candidateCache.length > cacheLimit) {
      _candidateCache.remove(_candidateCache.keys.first);
    }
    return pending;
  }
}

Uri? _safeArtworkUri(String? reference) {
  if (reference == null || reference.trim().isEmpty) return null;
  final uri = Uri.tryParse(reference.trim());
  return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty
      ? uri
      : null;
}

Future<Color?> _extractArtworkCandidate(Uri artworkUri) async {
  final provider = NetworkImage(artworkUri.toString());
  final stream = provider.resolve(const ImageConfiguration());
  final completer = Completer<ui.Image>();
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) {
      if (!completer.isCompleted) completer.complete(info.image);
      stream.removeListener(listener);
    },
    onError: (Object error, StackTrace? stackTrace) {
      if (!completer.isCompleted) completer.completeError(error, stackTrace);
      stream.removeListener(listener);
    },
  );
  stream.addListener(listener);
  final image = await completer.future;

  const sampleWidth = 48;
  const sampleHeight = 48;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawImageRect(
    image,
    Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
    const Rect.fromLTWH(0, 0, 48.0, 48.0),
    Paint()..filterQuality = FilterQuality.low,
  );
  final picture = recorder.endRecording();
  final sample = await picture.toImage(sampleWidth, sampleHeight);
  picture.dispose();
  try {
    final bytes = await sample.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (bytes == null) return null;
    return selectMovieAmbientCandidate(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      width: sampleWidth,
      height: sampleHeight,
    );
  } finally {
    sample.dispose();
  }
}

Color? selectMovieAmbientCandidate(
  Uint8List rgba, {
  required int width,
  required int height,
}) {
  if (width <= 0 || height <= 0 || rgba.length < width * height * 4) {
    return null;
  }

  const bucketCount = 24;
  final weights = List<double>.filled(bucketCount, 0);
  final red = List<double>.filled(bucketCount, 0);
  final green = List<double>.filled(bucketCount, 0);
  final blue = List<double>.filled(bucketCount, 0);
  var validPixels = 0;

  for (var offset = 0; offset + 3 < rgba.length; offset += 4) {
    if (rgba[offset + 3] < 200) continue;
    final color = Color.fromARGB(
      255,
      rgba[offset],
      rgba[offset + 1],
      rgba[offset + 2],
    );
    final hsl = HSLColor.fromColor(color);
    if (hsl.lightness < 0.08 || hsl.lightness > 0.92 || hsl.saturation < 0.12) {
      continue;
    }
    validPixels++;
    final bucket = ((hsl.hue / 360) * bucketCount).floor() % bucketCount;
    final luminanceSuitability = 1 - ((hsl.lightness - 0.48).abs() * 1.4);
    final weight = hsl.saturation * luminanceSuitability.clamp(0.25, 1);
    weights[bucket] += weight;
    red[bucket] += rgba[offset] * weight;
    green[bucket] += rgba[offset + 1] * weight;
    blue[bucket] += rgba[offset + 2] * weight;
  }

  if (validPixels < (width * height * 0.015).ceil()) return null;
  var bestBucket = 0;
  for (var index = 1; index < bucketCount; index++) {
    if (weights[index] > weights[bestBucket]) bestBucket = index;
  }
  final weight = weights[bestBucket];
  if (weight <= 0) return null;
  return Color.fromARGB(
    255,
    (red[bestBucket] / weight).round().clamp(0, 255),
    (green[bestBucket] / weight).round().clamp(0, 255),
    (blue[bestBucket] / weight).round().clamp(0, 255),
  );
}
