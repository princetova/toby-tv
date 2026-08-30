import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/catalogue/presentation/catalogue_home_selector.dart';
import 'package:toby_tv/features/catalogue/domain/catalogue_models.dart';

import 'catalogue_test_repository.dart';

void main() {
  test('category filtering never substitutes unrelated catalogue titles', () {
    final titles = [lumenDrift, quietCircuit, atlasStation];

    expect(
      CatalogueHomeSelector.forCategory(titles, CatalogueHomeCategory.horror),
      isEmpty,
    );

    final scienceFictionTitles = CatalogueHomeSelector.forCategory(
      titles,
      CatalogueHomeCategory.scienceFiction,
    );
    expect(
      scienceFictionTitles.map((title) => title.slug),
      containsAll(<String>['lumen-drift', 'atlas-station']),
    );
    expect(
      scienceFictionTitles.map((title) => title.slug),
      isNot(contains('the-quiet-circuit')),
    );
  });

  test('editorial rails stay empty until real discovery data is available', () {
    expect(
      CatalogueHomeSelector.forRail([lumenDrift, quietCircuit], 0),
      isEmpty,
    );
    expect(
      CatalogueHomeSelector.forRail([lumenDrift, quietCircuit], 12),
      isEmpty,
    );
  });

  test('title type and genres—not artwork—determine catalogue membership', () {
    const johnWick = CatalogueTitle(
      id: 'john-wick-id',
      kind: CatalogueKind.movie,
      title: 'John Wick',
      slug: 'john-wick',
      synopsis: 'A crime thriller.',
      releaseYear: 2014,
      maturityRating: '18',
      genres: [
        CatalogueGenre(name: 'Action', slug: 'action'),
        CatalogueGenre(name: 'Crime', slug: 'crime'),
        CatalogueGenre(name: 'Thriller', slug: 'thriller'),
      ],
      posterRef: 'https://cdn.example.test/custom-poster.jpg?v=2',
      backdropRef: 'https://cdn.example.test/custom-backdrop.jpg?v=2',
    );

    expect(johnWick.kind, CatalogueKind.movie);
    for (final category in [
      CatalogueHomeCategory.action,
      CatalogueHomeCategory.crime,
      CatalogueHomeCategory.thrillers,
    ]) {
      expect(CatalogueHomeSelector.forCategory([johnWick], category), [
        johnWick,
      ]);
    }
    expect(
      johnWick.genres.map((genre) => genre.slug),
      isNot(contains('animation')),
    );
    expect(bigBuckBunny.kind, CatalogueKind.movie);
    expect(
      CatalogueHomeSelector.forCategory([
        bigBuckBunny,
      ], CatalogueHomeCategory.action),
      isEmpty,
    );
  });
}
