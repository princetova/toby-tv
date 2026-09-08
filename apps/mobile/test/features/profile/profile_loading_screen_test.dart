import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/profile/domain/viewing_profile.dart';
import 'package:toby_tv/features/profile/presentation/profile_loading_screen.dart';
import 'package:toby_tv/features/profile/presentation/widgets/profile_avatar.dart';

const _monogram = 'assets/branding/toby_tv_monogram.png';

class _MissingMonogramBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) {
    if (key == _monogram) throw FlutterError('Fixture asset unavailable');
    return rootBundle.load(key);
  }
}

Widget _app({
  bool reducedMotion = true,
  ViewingProfile? profile,
  AssetBundle? bundle,
}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reducedMotion),
    child: DefaultAssetBundle(
      bundle: bundle ?? rootBundle,
      child: ProfileLoadingScreen(profile: profile),
    ),
  ),
);

void main() {
  testWidgets(
    'intermediate bootstrap loads the branded asset, not a T avatar',
    (tester) async {
      await tester.pumpWidget(_app());
      final finder = find.byKey(const ValueKey('profile-loading-monogram'));
      final image = tester.widget<Image>(finder);
      expect((image.image as AssetImage).assetName, _monogram);
      expect(image.fit, BoxFit.contain);
      expect(image.semanticLabel, 'TOBY TV');
      expect(tester.getSize(finder), const Size(220, 138));
      expect(find.byType(ProfileAvatar), findsNothing);
      expect(find.text('T'), findsNothing);
      expect(find.byIcon(Icons.person_outline_rounded), findsNothing);
      await tester.runAsync(
        () => precacheImage(image.image, tester.element(finder)),
      );
      await tester.pump();
      expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
      expect(tester.takeException(), isNull);
      final scale = tester.widget<Transform>(
        find.ancestor(of: finder, matching: find.byType(Transform)).first,
      );
      expect(scale.transform.entry(0, 0), 1);
      expect(
        tester
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .value,
        0.74,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('missing monogram falls back safely without a textual initial', (
    tester,
  ) async {
    await tester.pumpWidget(_app(bundle: _MissingMonogramBundle()));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
    expect(find.text('T'), findsNothing);
    expect(find.byType(ProfileAvatar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'existing loading motion and selected-profile avatar are retained',
    (tester) async {
      await tester.pumpWidget(_app(reducedMotion: false));
      final finder = find.byKey(const ValueKey('profile-loading-monogram'));
      double scale() => tester
          .widget<Transform>(
            find.ancestor(of: finder, matching: find.byType(Transform)).first,
          )
          .transform
          .entry(0, 0);
      final initialScale = scale();
      await tester.pump(const Duration(milliseconds: 360));
      expect(scale(), greaterThan(initialScale));
      expect(
        tester
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .value,
        isNull,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        _app(
          profile: const ViewingProfile(id: 'fixture-profile', name: 'Viewer'),
        ),
      );
      expect(find.byType(ProfileAvatar), findsOneWidget);
      expect(
        find.byKey(const ValueKey('profile-loading-monogram')),
        findsNothing,
      );
      expect(find.text('V'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
