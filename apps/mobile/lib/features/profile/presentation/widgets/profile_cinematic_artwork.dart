import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../catalogue/domain/catalogue_models.dart';
import '../../../catalogue/presentation/widgets/catalogue_artwork.dart';
import '../../application/profile_artwork_image.dart';
import '../../application/profile_artwork_snapshot_store.dart';

class ProfileCinematicArtwork extends StatelessWidget {
  const ProfileCinematicArtwork({
    this.size = 320,
    this.glowStrength = 1,
    super.key,
  });

  static const assetPath = 'assets/branding/toby_tv_monogram2.png';

  final double size;
  final double glowStrength;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'TOBY TV monogram artwork',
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

/// A viewer-safe selection for the dedicated Profile Entry movie endpoint.
/// The backend owns eligibility and deterministic newest-first ordering; the
/// client only enforces the final presentation guard (movie + usable poster).
List<ProfileArtworkCandidate> selectProfileArtwork(
  Iterable<CatalogueTitle> titles, {
  int limit = 3,
}) {
  final selected = <ProfileArtworkCandidate>[];
  final seen = <String>{};
  for (final title in titles) {
    if (title.kind != CatalogueKind.movie) continue;
    if (!seen.add(title.id)) continue;
    // Profile Entry is composed for a portrait phone canvas. A poster retains
    // the subject and embedded title treatment far better than a landscape
    // backdrop; the backdrop remains a safe fallback for older catalogue data.
    final poster = _usableArtworkUri(
      title.posterRef,
      expiresAt: title.posterArtworkExpiresAt,
    );
    if (poster == null) continue;
    selected.add(
      ProfileArtworkCandidate(
        titleId: title.id,
        title: title.title,
        artworkUri: poster,
        isPortrait: true,
        artworkIdentity: _artworkIdentity(poster),
      ),
    );
    if (selected.length == limit) break;
  }
  return List.unmodifiable(selected);
}

/// Converts an already-validated persistent cache snapshot into renderable
/// candidates. It deliberately has no network fallback: a cache hit must be
/// available at frame one even if the API is slow or unreachable.
List<ProfileArtworkCandidate> selectCachedProfileArtwork(
  Iterable<ProfileArtworkSnapshot> snapshots,
) => List.unmodifiable(
  snapshots
      .where((snapshot) => snapshot.localPath != null)
      .map(
        (snapshot) => ProfileArtworkCandidate(
          titleId: snapshot.titleId,
          title: snapshot.title,
          artworkUri: null,
          localPath: snapshot.localPath,
          artworkIdentity: snapshot.artworkIdentity,
          isPortrait: snapshot.isPortrait,
          cachedPalette:
              snapshot.ambientColor != null && snapshot.panelColor != null
              ? ProfileArtworkPalette(
                  ambientColor: snapshot.ambientColor!,
                  panelColor: snapshot.panelColor!,
                )
              : null,
        ),
      )
      .take(3),
);

Uri? _usableArtworkUri(String? reference, {DateTime? expiresAt}) =>
    expiresAt?.isBefore(DateTime.now()) ?? false
    ? null
    : resolvedHttpsArtworkUri(reference);

String _artworkIdentity(Uri uri) =>
    '${uri.scheme}://${uri.authority}${uri.path}';

class ProfileArtworkCandidate {
  const ProfileArtworkCandidate({
    required this.titleId,
    required this.title,
    required this.artworkUri,
    required this.artworkIdentity,
    required this.isPortrait,
    this.localPath,
    this.cachedPalette,
  });

  final String titleId;
  final String title;
  final Uri? artworkUri;
  final String artworkIdentity;
  final bool isPortrait;
  final String? localPath;
  final ProfileArtworkPalette? cachedPalette;

  @override
  bool operator ==(Object other) =>
      other is ProfileArtworkCandidate &&
      other.titleId == titleId &&
      other.artworkIdentity == artworkIdentity &&
      other.localPath == localPath &&
      other.isPortrait == isPortrait;

  @override
  int get hashCode =>
      Object.hash(titleId, artworkIdentity, localPath, isPortrait);
}

class ProfileArtworkPalette {
  const ProfileArtworkPalette({
    required this.ambientColor,
    required this.panelColor,
  });

  const ProfileArtworkPalette.nearBlack()
    : ambientColor = const Color(0xFF030507),
      panelColor = const Color(0xFF030507);

  final Color ambientColor;
  final Color panelColor;

  @override
  bool operator ==(Object other) =>
      other is ProfileArtworkPalette &&
      other.ambientColor == ambientColor &&
      other.panelColor == panelColor;

  @override
  int get hashCode => Object.hash(ambientColor, panelColor);
}

class ProfileArtworkStage extends StatefulWidget {
  const ProfileArtworkStage({
    required this.titles,
    required this.onPaletteChanged,
    required this.isLoading,
    this.cachedSnapshots = const [],
    this.onPaletteResolved,
    this.visibleDuration = const Duration(milliseconds: 5200),
    this.transitionDuration = const Duration(milliseconds: 1100),
    super.key,
  });

  final Iterable<CatalogueTitle> titles;
  final ValueChanged<ProfileArtworkPalette> onPaletteChanged;
  final bool isLoading;
  final Iterable<ProfileArtworkSnapshot> cachedSnapshots;
  final ValueChanged<({String titleId, ProfileArtworkPalette palette})>?
  onPaletteResolved;
  final Duration visibleDuration;
  final Duration transitionDuration;

  @override
  State<ProfileArtworkStage> createState() => _ProfileArtworkStageState();
}

class _ProfileArtworkStageState extends State<ProfileArtworkStage> {
  static const _nearBlack = Color(0xFF030507);

  Timer? _rotation;
  List<ProfileArtworkCandidate> _items = const [];
  final Map<String, ProfileArtworkPalette> _palettes = {};
  var _index = 0;
  var _rotationStarted = false;

  @override
  void initState() {
    super.initState();
    _replaceItems(_selectItems());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _precacheItems();
    _resolveAtmospheres();
  }

  @override
  void didUpdateWidget(covariant ProfileArtworkStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = _selectItems();
    if (_sameItems(_items, next)) return;
    _replaceItems(next);
    _precacheItems();
    _resolveAtmospheres();
  }

  @override
  void dispose() {
    _rotation?.cancel();
    super.dispose();
  }

  void _replaceItems(List<ProfileArtworkCandidate> items) {
    _rotation?.cancel();
    _items = items;
    _rotationStarted = false;
    for (final item in items) {
      final palette = item.cachedPalette;
      if (palette != null) _palettes[item.titleId] = palette;
    }
    _index = 0;
    _notifyCurrentAtmosphere();
  }

  void _startRotationAfterFirstFrame() {
    if (_rotationStarted ||
        _items.length < 2 ||
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false)) {
      return;
    }
    _rotationStarted = true;
    _rotation = Timer.periodic(widget.visibleDuration, (_) {
      if (!mounted || _items.length < 2) return;
      setState(() => _index = (_index + 1) % _items.length);
      _notifyCurrentAtmosphere();
    });
  }

  void _precacheItems() {
    for (final item in _items) {
      final provider = _imageProvider(item);
      if (provider == null) continue;
      precacheImage(provider, context, onError: (_, _) {});
    }
  }

  void _resolveAtmospheres() {
    for (final item in _items) {
      if (_palettes.containsKey(item.titleId)) continue;
      _resolvePalette(item);
    }
  }

  Future<void> _resolvePalette(ProfileArtworkCandidate item) async {
    final provider = _imageProvider(item);
    if (provider == null) return;
    final palette = await _extractPalette(provider);
    if (!mounted || !_items.contains(item)) return;
    setState(() => _palettes[item.titleId] = palette);
    widget.onPaletteResolved?.call((titleId: item.titleId, palette: palette));
    if (_items[_index.clamp(0, _items.length - 1)] == item) {
      widget.onPaletteChanged(palette);
    }
  }

  Future<ProfileArtworkPalette> _extractPalette(
    ImageProvider<Object> provider,
  ) async {
    final completer = Completer<ui.Image>();
    final stream = provider.resolve(createLocalImageConfiguration(context));
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (image, _) {
        stream.removeListener(listener);
        if (!completer.isCompleted) completer.complete(image.image);
      },
      onError: (_, _) {
        stream.removeListener(listener);
        if (!completer.isCompleted) {
          completer.completeError(StateError('image'));
        }
      },
    );
    stream.addListener(listener);

    try {
      final image = await completer.future;
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (bytes == null) return const ProfileArtworkPalette.nearBlack();
      final xStep = (image.width / 30).ceil().clamp(1, image.width);
      final yStep = (image.height / 30).ceil().clamp(1, image.height);
      var red = 0;
      var green = 0;
      var blue = 0;
      var samples = 0;
      for (var y = 0; y < image.height; y += yStep) {
        for (var x = 0; x < image.width; x += xStep) {
          final offset = (y * image.width + x) * 4;
          if (bytes.getUint8(offset + 3) < 160) continue;
          red += bytes.getUint8(offset);
          green += bytes.getUint8(offset + 1);
          blue += bytes.getUint8(offset + 2);
          samples++;
        }
      }
      if (samples == 0) return const ProfileArtworkPalette.nearBlack();
      final source = Color.fromARGB(
        255,
        red ~/ samples,
        green ~/ samples,
        blue ~/ samples,
      );
      return ProfileArtworkPalette(
        ambientColor: Color.lerp(source, _nearBlack, 0.45)!,
        panelColor: Color.lerp(source, _nearBlack, 0.32)!,
      );
    } catch (_) {
      return const ProfileArtworkPalette.nearBlack();
    }
  }

  void _notifyCurrentAtmosphere() {
    if (_items.isEmpty) {
      widget.onPaletteChanged(const ProfileArtworkPalette.nearBlack());
      return;
    }
    final item = _items[_index.clamp(0, _items.length - 1)];
    widget.onPaletteChanged(
      _palettes[item.titleId] ?? const ProfileArtworkPalette.nearBlack(),
    );
  }

  void _removeFailedItem(ProfileArtworkCandidate item) {
    if (!mounted || !_items.contains(item)) return;
    setState(() {
      final current = _items.where((candidate) => candidate != item).toList();
      _replaceItems(current);
    });
  }

  bool _sameItems(
    List<ProfileArtworkCandidate> left,
    List<ProfileArtworkCandidate> right,
  ) =>
      left.length == right.length &&
      Iterable.generate(
        left.length,
      ).every((index) => left[index] == right[index]);

  List<ProfileArtworkCandidate> _selectItems() {
    final cached = selectCachedProfileArtwork(widget.cachedSnapshots);
    return cached.isNotEmpty ? cached : selectProfileArtwork(widget.titles);
  }

  ImageProvider<Object>? _imageProvider(ProfileArtworkCandidate item) =>
      profileArtworkLocalImage(item.localPath) ??
      (item.artworkUri == null
          ? null
          : NetworkImage(item.artworkUri.toString()));

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) {
      // Keep the same shallow profile environment while discovery is loading
      // or temporarily unavailable. Only the monogram waits for a confirmed
      // empty result, so a dark loading state never becomes a hard black cut.
      return _ProfileArtworkFallback(showMonogram: !widget.isLoading);
    }
    final item = _items[_index.clamp(0, _items.length - 1)];
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final palette =
        _palettes[item.titleId] ?? const ProfileArtworkPalette.nearBlack();
    final imageProvider = _imageProvider(item);
    if (imageProvider == null) {
      return _ProfileArtworkFallback(showMonogram: !widget.isLoading);
    }
    return Semantics(
      image: true,
      label: '${item.title} artwork',
      child: ClipRect(
        child: AnimatedSwitcher(
          duration: reducedMotion ? Duration.zero : widget.transitionDuration,
          switchInCurve: Curves.easeInOutCubic,
          switchOutCurve: Curves.easeInOutCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 1.035, end: 1).animate(animation),
              child: child,
            ),
          ),
          child: _ProfileArtworkFrame(
            key: ValueKey(
              '${item.artworkIdentity}-${item.localPath ?? 'network'}',
            ),
            item: item,
            imageProvider: imageProvider,
            palette: palette,
            transitionDuration: reducedMotion
                ? Duration.zero
                : widget.transitionDuration,
            onImageReady: _startRotationAfterFirstFrame,
            onImageError: () => _removeFailedItem(item),
          ),
        ),
      ),
    );
  }
}

class _ProfileArtworkFrame extends StatelessWidget {
  const _ProfileArtworkFrame({
    required this.item,
    required this.imageProvider,
    required this.palette,
    required this.transitionDuration,
    required this.onImageReady,
    required this.onImageError,
    super.key,
  });

  final ProfileArtworkCandidate item;
  final ImageProvider<Object> imageProvider;
  final ProfileArtworkPalette palette;
  final Duration transitionDuration;
  final VoidCallback onImageReady;
  final VoidCallback onImageError;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final height = constraints.maxHeight;
      final artworkHeight = height * 0.73;
      final blurTop = height * 0.56;
      final panelTop = height * 0.73;

      Widget artwork({Key? key}) => Image(
        image: imageProvider,
        key: key,
        fit: BoxFit.cover,
        // A portrait poster remains fully legible at the top of the phone;
        // landscape artwork only reaches this path as a legacy fallback.
        alignment: item.isPortrait ? Alignment.topCenter : Alignment.center,
        filterQuality: FilterQuality.high,
        gaplessPlayback: true,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (frame != null || wasSynchronouslyLoaded) {
            WidgetsBinding.instance.addPostFrameCallback((_) => onImageReady());
          }
          return child;
        },
        errorBuilder: (_, _, _) {
          WidgetsBinding.instance.addPostFrameCallback((_) => onImageError());
          return const ColoredBox(color: Color(0xFF030507));
        },
      );

      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: artworkHeight,
            child: TweenAnimationBuilder<double>(
              duration: transitionDuration,
              tween: Tween(begin: 1.0, end: 1.02),
              curve: Curves.easeOutCubic,
              builder: (context, scale, child) => Transform.scale(
                scale: scale,
                alignment: Alignment.topCenter,
                child: child,
              ),
              child: artwork(
                key: ValueKey('profile-artwork-stage-${item.titleId}'),
              ),
            ),
          ),
          Positioned(
            top: blurTop,
            left: 0,
            right: 0,
            height: height * 0.20,
            child: ClipRect(
              child: Stack(
                children: [
                  Transform.translate(
                    offset: Offset(0, -blurTop),
                    child: SizedBox(
                      height: artworkHeight,
                      width: constraints.maxWidth,
                      child: ImageFiltered(
                        imageFilter: ui.ImageFilter.blur(sigmaX: 4, sigmaY: 10),
                        child: artwork(),
                      ),
                    ),
                  ),
                  ColoredBox(
                    color: palette.ambientColor.withValues(alpha: 0.35),
                  ),
                ],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, 0.53, 0.63, 0.73, 0.82, 1],
                colors: [
                  Colors.black.withValues(alpha: 0.18),
                  Colors.transparent,
                  palette.ambientColor.withValues(alpha: 0.28),
                  palette.ambientColor.withValues(alpha: 0.90),
                  palette.panelColor.withValues(alpha: 0.98),
                  palette.panelColor,
                ],
              ),
            ),
          ),
          Positioned(
            top: panelTop,
            left: 0,
            right: 0,
            bottom: 0,
            child: ClipPath(
              clipper: const ProfilePanelClipper(),
              child: AnimatedContainer(
                duration: transitionDuration,
                curve: Curves.easeInOutCubic,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      palette.panelColor,
                      Color.lerp(
                        palette.panelColor,
                        const Color(0xFF030507),
                        0.25,
                      )!,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

class ProfilePanelClipper extends CustomClipper<Path> {
  const ProfilePanelClipper();

  @override
  Path getClip(Size size) {
    const edgeY = 28.0;
    const centerY = 0.0;
    return Path()
      ..moveTo(0, edgeY)
      ..cubicTo(
        size.width * 0.24,
        15,
        size.width * 0.36,
        centerY,
        size.width * 0.50,
        centerY,
      )
      ..cubicTo(
        size.width * 0.64,
        centerY,
        size.width * 0.76,
        15,
        size.width,
        edgeY,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
  }

  @override
  bool shouldReclip(covariant ProfilePanelClipper oldClipper) => false;
}

class _ProfileArtworkFallback extends StatelessWidget {
  const _ProfileArtworkFallback({required this.showMonogram});

  final bool showMonogram;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF030507), Color(0xFF06111D)],
            ),
          ),
        ),
        if (showMonogram)
          const Align(
            alignment: Alignment(0, -0.24),
            child: ProfileCinematicArtwork(size: 104, glowStrength: 0.42),
          ),
        Positioned(
          top: constraints.maxHeight * 0.73,
          left: 0,
          right: 0,
          bottom: 0,
          child: ClipPath(
            clipper: const ProfilePanelClipper(),
            child: const ColoredBox(color: Color(0xFF07182B)),
          ),
        ),
      ],
    ),
  );
}
