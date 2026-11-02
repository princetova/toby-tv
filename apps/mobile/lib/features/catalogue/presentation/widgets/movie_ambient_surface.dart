import 'dart:async';

import 'package:flutter/material.dart';

import '../../application/movie_ambient_resolver.dart';
import '../../domain/movie_ambient_palette.dart';

typedef MovieAmbientBuilder =
    Widget Function(BuildContext context, MovieAmbientPalette palette);

class MovieAmbientSurface extends StatefulWidget {
  const MovieAmbientSurface({
    required this.builder,
    this.backdropRef,
    this.posterRef,
    this.resolver,
    this.duration = const Duration(milliseconds: 280),
    super.key,
  });

  final String? backdropRef;
  final String? posterRef;
  final MovieAmbientResolver? resolver;
  final Duration duration;
  final MovieAmbientBuilder builder;

  @override
  State<MovieAmbientSurface> createState() => _MovieAmbientSurfaceState();
}

class _MovieAmbientSurfaceState extends State<MovieAmbientSurface> {
  MovieAmbientPalette? _palette;
  String? _requestKey;
  var _generation = 0;
  var _scheduled = false;

  MovieAmbientResolver get _resolver =>
      widget.resolver ?? MovieAmbientResolver.shared;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleResolution();
  }

  @override
  void didUpdateWidget(covariant MovieAmbientSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.backdropRef != widget.backdropRef ||
        oldWidget.posterRef != widget.posterRef ||
        oldWidget.resolver != widget.resolver) {
      _scheduleResolution();
    }
  }

  void _scheduleResolution() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      unawaited(_resolve());
    });
  }

  Future<void> _resolve() async {
    final brightness = Theme.of(context).brightness;
    final identity = _resolver.artworkIdentity(
      backdropRef: widget.backdropRef,
      posterRef: widget.posterRef,
    );
    final requestKey = '${brightness.name}:$identity';
    if (_requestKey == requestKey) return;
    _requestKey = requestKey;
    final generation = ++_generation;
    final resolved = await _resolver.resolve(
      brightness: brightness,
      backdropRef: widget.backdropRef,
      posterRef: widget.posterRef,
    );
    if (!mounted || generation != _generation || _requestKey != requestKey) {
      return;
    }
    setState(() => _palette = resolved);
  }

  @override
  Widget build(BuildContext context) {
    final fallback = MovieAmbientPalette.fallback(Theme.of(context).brightness);
    return TweenAnimationBuilder<MovieAmbientPalette>(
      duration: widget.duration,
      curve: Curves.easeOutCubic,
      tween: _MovieAmbientPaletteTween(end: _palette ?? fallback),
      builder: (context, palette, _) => widget.builder(context, palette),
    );
  }
}

class _MovieAmbientPaletteTween extends Tween<MovieAmbientPalette> {
  _MovieAmbientPaletteTween({required super.end});

  @override
  MovieAmbientPalette lerp(double t) =>
      MovieAmbientPalette.lerp(begin ?? end!, end!, t);
}
