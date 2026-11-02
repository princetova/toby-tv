import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/design_system/tokens/app_colors.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/catalogue/application/movie_ambient_resolver.dart';
import 'package:toby_tv/features/catalogue/domain/catalogue_models.dart';
import 'package:toby_tv/features/catalogue/domain/movie_ambient_palette.dart';
import 'package:toby_tv/features/catalogue/presentation/movie_details_screen.dart';
import 'package:toby_tv/features/catalogue/presentation/widgets/movie_ambient_surface.dart';

import 'catalogue_test_repository.dart';

void main() {
  group('ambient candidate selection', () {
    test('blue artwork produces a controlled cool accent', () {
      final candidate = selectMovieAmbientCandidate(
        _solidRgba(const Color(0xFF00AFFF)),
        width: 16,
        height: 16,
      );
      final palette = normalizeMovieAmbientPalette(candidate!, Brightness.dark);
      final hsl = HSLColor.fromColor(palette.accent);

      expect(hsl.hue, inInclusiveRange(175, 245));
      expect(hsl.saturation, lessThanOrEqualTo(0.59));
      expect(hsl.lightness, inInclusiveRange(0.39, 0.53));
    });

    test('neon red is softened into a cinematic red', () {
      final palette = normalizeMovieAmbientPalette(
        const Color(0xFFFF0000),
        Brightness.dark,
      );
      final hsl = HSLColor.fromColor(palette.accent);

      expect(hsl.hue, anyOf(lessThan(8), greaterThan(352)));
      expect(hsl.saturation, lessThanOrEqualTo(0.59));
      expect(hsl.lightness, lessThanOrEqualTo(0.53));
      expect(palette.softAccent, isNot(const Color(0xFFFF0000)));
    });

    test('near-black and white or gray images yield no candidate', () {
      for (final color in const [
        Color(0xFF030406),
        Color(0xFFFFFFFF),
        Color(0xFF888888),
      ]) {
        expect(
          selectMovieAmbientCandidate(_solidRgba(color), width: 16, height: 16),
          isNull,
        );
      }
    });

    test('dark and light palettes retain readable foreground contrast', () {
      for (final brightness in Brightness.values) {
        final palette = normalizeMovieAmbientPalette(
          const Color(0xFF7C00FF),
          brightness,
        );
        expect(
          movieAmbientContrastRatio(palette.accent, palette.onAccent),
          greaterThanOrEqualTo(4.5),
        );
        final pageText = brightness == Brightness.dark
            ? AppColors.onSurface
            : const Color(0xFF141B27);
        expect(
          movieAmbientContrastRatio(palette.surfaceTint, pageText),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    test('visually different artwork produces materially different fields', () {
      final cool = normalizeMovieAmbientPalette(
        const Color(0xFF168FD0),
        Brightness.dark,
      );
      final warm = normalizeMovieAmbientPalette(
        const Color(0xFFC34B25),
        Brightness.dark,
      );

      expect(_rgbDistance(cool.surfaceTint, warm.surfaceTint), greaterThan(35));
      expect(cool.surfaceTint, isNot(AppColors.background));
      expect(warm.surfaceTint, isNot(AppColors.background));
    });
  });

  group('ambient artwork resolver', () {
    test('prefers backdrop, then poster, then sapphire fallback', () async {
      final preferredCalls = <String>[];
      final preferredResolver = MovieAmbientResolver(
        extractor: (uri) async {
          preferredCalls.add(uri.toString());
          return const Color(0xFF206090);
        },
      );
      await preferredResolver.resolve(
        brightness: Brightness.dark,
        backdropRef: 'https://art.example/preferred-backdrop.jpg',
        posterRef: 'https://art.example/unneeded-poster.jpg',
      );
      expect(preferredCalls, ['https://art.example/preferred-backdrop.jpg']);

      final calls = <String>[];
      final resolver = MovieAmbientResolver(
        extractor: (uri) async {
          calls.add(uri.toString());
          if (uri.path.contains('backdrop')) return null;
          return const Color(0xFFB04020);
        },
      );

      final palette = await resolver.resolve(
        brightness: Brightness.dark,
        backdropRef: 'https://art.example/backdrop.jpg',
        posterRef: 'https://art.example/poster.jpg',
      );
      expect(calls, [
        'https://art.example/backdrop.jpg',
        'https://art.example/poster.jpg',
      ]);
      expect(HSLColor.fromColor(palette.accent).hue, lessThan(30));

      calls.clear();
      final fallback = await resolver.resolve(
        brightness: Brightness.dark,
        backdropRef: 'not-a-safe-artwork-url',
      );
      expect(calls, isEmpty);
      expect(
        fallback.accent,
        MovieAmbientPalette.fallback(Brightness.dark).accent,
      );
    });

    test('decode failure is invisible and falls back safely', () async {
      final resolver = MovieAmbientResolver(
        extractor: (_) async => throw StateError('decode failed'),
      );
      final palette = await resolver.resolve(
        brightness: Brightness.light,
        backdropRef: 'https://art.example/broken.jpg',
      );

      expect(
        palette.accent,
        MovieAmbientPalette.fallback(Brightness.light).accent,
      );
    });

    test(
      'reuses bounded cache and a changed reference extracts again',
      () async {
        var calls = 0;
        final resolver = MovieAmbientResolver(
          cacheLimit: 2,
          extractor: (_) async {
            calls++;
            return const Color(0xFF147A9C);
          },
        );

        await resolver.resolve(
          brightness: Brightness.dark,
          backdropRef: 'https://art.example/a.jpg',
        );
        await resolver.resolve(
          brightness: Brightness.light,
          backdropRef: 'https://art.example/a.jpg',
        );
        expect(calls, 1);

        await resolver.resolve(
          brightness: Brightness.dark,
          backdropRef: 'https://art.example/b.jpg',
        );
        expect(calls, 2);

        await resolver.resolve(
          brightness: Brightness.dark,
          backdropRef: 'https://art.example/c.jpg',
        );
        await resolver.resolve(
          brightness: Brightness.dark,
          backdropRef: 'https://art.example/a.jpg',
        );
        expect(calls, 4, reason: 'the oldest of two cache entries is evicted');
      },
    );
  });

  group('ambient surface lifecycle', () {
    testWidgets('renders sapphire immediately and crossfades when ready', (
      tester,
    ) async {
      final gate = Completer<Color?>();
      final resolver = MovieAmbientResolver(extractor: (_) => gate.future);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: MovieAmbientSurface(
            backdropRef: 'https://art.example/a.jpg',
            resolver: resolver,
            builder: (_, palette) => ColoredBox(
              key: const ValueKey('ambient-color'),
              color: palette.accent,
            ),
          ),
        ),
      );

      final fallback = MovieAmbientPalette.fallback(Brightness.dark).accent;
      expect(_surfaceColor(tester), fallback);
      await tester.pump();
      gate.complete(const Color(0xFFC84020));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final inFlight = _surfaceColor(tester);
      final target = normalizeMovieAmbientPalette(
        const Color(0xFFC84020),
        Brightness.dark,
      ).accent;
      expect(inFlight, isNot(fallback));
      expect(inFlight, isNot(target));
      await tester.pump(const Duration(milliseconds: 180));
      expect(_surfaceColor(tester), target);
    });

    testWidgets('late Movie A extraction cannot repaint Movie B', (
      tester,
    ) async {
      final gates = <String, Completer<Color?>>{};
      final resolver = MovieAmbientResolver(
        extractor: (uri) =>
            gates.putIfAbsent(uri.path, Completer<Color?>.new).future,
      );
      var artwork = 'https://art.example/a.jpg';
      late StateSetter rebuild;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return MovieAmbientSurface(
                backdropRef: artwork,
                resolver: resolver,
                builder: (_, palette) => ColoredBox(
                  key: const ValueKey('ambient-color'),
                  color: palette.accent,
                ),
              );
            },
          ),
        ),
      );
      await tester.pump();
      rebuild(() => artwork = 'https://art.example/b.jpg');
      await tester.pump();
      await tester.pump();

      gates['/a.jpg']!.complete(const Color(0xFFC82020));
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        _surfaceColor(tester),
        MovieAmbientPalette.fallback(Brightness.dark).accent,
      );

      gates['/b.jpg']!.complete(const Color(0xFF20A0C8));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 280));
      expect(
        _surfaceColor(tester),
        normalizeMovieAmbientPalette(
          const Color(0xFF20A0C8),
          Brightness.dark,
        ).accent,
      );
    });

    testWidgets('Movie Details renders before palette extraction completes', (
      tester,
    ) async {
      const title = CatalogueTitle(
        id: 'movie-ambient',
        kind: CatalogueKind.movie,
        title: 'Immediate Atmosphere',
        slug: 'immediate-atmosphere',
        synopsis: 'Details remain usable while ambience resolves.',
        releaseYear: 2026,
        maturityRating: 'PG',
        backdropRef: 'https://art.example/pending.jpg',
        genres: [],
      );
      final repositoryGate = Completer<void>();
      final paletteGate = Completer<Color?>();
      final repository = FakeCatalogueRepository(
        items: const [title],
        movieGate: repositoryGate,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            catalogueRepositoryProvider.overrideWithValue(repository),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: MovieDetailsScreen(
              slug: title.slug,
              initialTitle: title,
              ambientResolver: MovieAmbientResolver(
                extractor: (_) => paletteGate.future,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text(title.title), findsOneWidget);
      expect(find.text(title.synopsis), findsOneWidget);
      expect(
        find.byKey(const ValueKey('movie-details-ambient-surface')),
        findsOneWidget,
      );
    });

    testWidgets('Movie Details layers atmosphere then returns to TOBYTV navy', (
      tester,
    ) async {
      const title = CatalogueTitle(
        id: 'movie-layered-ambient',
        kind: CatalogueKind.movie,
        title: 'Layered Atmosphere',
        slug: 'layered-atmosphere',
        synopsis: 'A visible but controlled ambient transition.',
        releaseYear: 2026,
        maturityRating: 'PG',
        backdropRef: 'https://art.example/warm.jpg',
        genres: [],
      );
      final repository = FakeCatalogueRepository(
        items: const [title],
        movieGate: Completer<void>(),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            catalogueRepositoryProvider.overrideWithValue(repository),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: MovieDetailsScreen(
              slug: title.slug,
              initialTitle: title,
              ambientResolver: MovieAmbientResolver(
                extractor: (_) async => const Color(0xFFC34B25),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 280));

      final expected = normalizeMovieAmbientPalette(
        const Color(0xFFC34B25),
        Brightness.dark,
      );
      final surface = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('movie-details-ambient-surface')),
      );
      final surfaceGradient =
          (surface.decoration as BoxDecoration).gradient as LinearGradient;
      expect(surfaceGradient.colors.first, expected.surfaceTint);
      expect(surfaceGradient.colors.last, AppColors.background);

      final heroFade = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('movie-details-hero-fade')),
      );
      final heroGradient =
          (heroFade.decoration as BoxDecoration).gradient as LinearGradient;
      expect(heroGradient.colors.last, expected.surfaceTint);
      expect(
        find.byKey(const ValueKey('movie-details-ambient-radial-field')),
        findsOneWidget,
      );
    });
  });
}

Uint8List _solidRgba(Color color) {
  final rgba = Uint8List(16 * 16 * 4);
  final argb = color.toARGB32();
  final red = (argb >> 16) & 0xFF;
  final green = (argb >> 8) & 0xFF;
  final blue = argb & 0xFF;
  for (var offset = 0; offset < rgba.length; offset += 4) {
    rgba[offset] = red;
    rgba[offset + 1] = green;
    rgba[offset + 2] = blue;
    rgba[offset + 3] = 255;
  }
  return rgba;
}

Color _surfaceColor(WidgetTester tester) => tester
    .widget<ColoredBox>(find.byKey(const ValueKey('ambient-color')))
    .color;

double _rgbDistance(Color first, Color second) {
  final firstValue = first.toARGB32();
  final secondValue = second.toARGB32();
  final red = ((firstValue >> 16) & 0xFF) - ((secondValue >> 16) & 0xFF);
  final green = ((firstValue >> 8) & 0xFF) - ((secondValue >> 8) & 0xFF);
  final blue = (firstValue & 0xFF) - (secondValue & 0xFF);
  return (red.abs() + green.abs() + blue.abs()).toDouble();
}
