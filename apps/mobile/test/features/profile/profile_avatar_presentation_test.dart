import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/profile/presentation/widgets/profile_avatar.dart';

class _ControlledImage extends ImageProvider<_ControlledImage> {
  final ready = Completer<ImageInfo>();
  @override
  Future<_ControlledImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);
  @override
  ImageStreamCompleter loadImage(
    _ControlledImage key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(ready.future);
}

Future<ui.Image> bitmap(WidgetTester tester, int width) async =>
    (await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawRect(
        Rect.fromLTWH(0, 0, width.toDouble(), 1),
        Paint()..color = Colors.blue,
      );
      final picture = recorder.endRecording();
      final image = await picture.toImage(width, 1);
      picture.dispose();
      return image;
    }))!;

void main() {
  testWidgets('default avatar uses a restrained semantic outline', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Center(child: ProfileAvatar(name: 'Daniel', size: 48)),
      ),
    );

    final avatar = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(ProfileAvatar),
            matching: find.byType(Container),
          )
          .first,
    );
    final decoration = avatar.decoration! as BoxDecoration;
    final border = decoration.border! as Border;
    expect(border.top.width, 1);
    expect(border.top.color, isNot(Colors.white));
    expect(decoration.boxShadow!.single.blurRadius, 16);
  });

  testWidgets('small avatars request a device-pixel-aware bounded decode', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetDevicePixelRatio);
    final controlled = _ControlledImage();

    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: ProfileAvatar(
            identityKey: 'owner-a',
            name: 'A',
            avatarRef: 'https://example.test/avatar',
            size: 48,
            imageProvider: (_) => controlled,
          ),
        ),
      ),
    );

    final provider = tester.widget<Image>(find.byType(Image)).image;
    expect(provider, isA<ResizeImage>());
    expect((provider as ResizeImage).width, 144);
    expect(provider.policy, ResizeImagePolicy.fit);
    expect(tester.widget<Image>(find.byType(Image)).fit, BoxFit.cover);
    expect(provider.height, 144);
  });

  testWidgets('large high-density avatars cap decoding at upload bounds', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 4;
    addTearDown(tester.view.resetDevicePixelRatio);
    final controlled = _ControlledImage();

    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: ProfileAvatar(
            identityKey: 'owner-a',
            name: 'A',
            avatarRef: 'https://example.test/avatar',
            size: 160,
            imageProvider: (_) => controlled,
          ),
        ),
      ),
    );

    final provider = tester.widget<Image>(find.byType(Image)).image;
    expect((provider as ResizeImage).width, 512);
    expect(provider.height, 512);
  });

  testWidgets(
    'same-owner avatar retains decoded image until replacement is decoded, even on rename',
    (tester) async {
      final old = _ControlledImage(), next = _ControlledImage();
      final oldImage = await bitmap(tester, 2),
          nextImage = await bitmap(tester, 3);
      Widget view(String uri, String name) => MaterialApp(
        home: Center(
          child: ProfileAvatar(
            identityKey: 'owner-a',
            name: name,
            avatarRef: uri,
            imageProvider: (_) => uri.endsWith('old') ? old : next,
          ),
        ),
      );
      await tester.pumpWidget(view('https://example.test/old', 'Old name'));
      expect(
        find.byKey(const ValueKey('profile-avatar-initials')),
        findsOneWidget,
      );
      expect(find.text('O'), findsOneWidget);
      old.ready.complete(ImageInfo(image: oldImage));
      await tester.pumpAndSettle();
      expect(tester.widget<RawImage>(find.byType(RawImage)).image!.width, 2);
      await tester.pumpWidget(view('https://example.test/new', 'New name'));
      expect(tester.widget<RawImage>(find.byType(RawImage)).image!.width, 2);
      expect(
        find.byKey(const ValueKey('profile-avatar-initials')),
        findsNothing,
      );
      next.ready.complete(ImageInfo(image: nextImage));
      await tester.pumpAndSettle();
      expect(tester.widget<RawImage>(find.byType(RawImage)).image!.width, 3);
      await tester.pumpWidget(const SizedBox());
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    },
  );
  testWidgets(
    'another owner never sees the previous decoded avatar; removal uses initials',
    (tester) async {
      final old = _ControlledImage(), next = _ControlledImage();
      final oldImage = await bitmap(tester, 2),
          nextImage = await bitmap(tester, 3);
      Widget view(String owner, String? uri) => MaterialApp(
        home: Center(
          child: ProfileAvatar(
            identityKey: owner,
            name: owner,
            avatarRef: uri,
            imageProvider: (_) => owner == 'A' ? old : next,
          ),
        ),
      );
      await tester.pumpWidget(view('A', 'https://example.test/a'));
      old.ready.complete(ImageInfo(image: oldImage));
      await tester.pumpAndSettle();
      expect(tester.widget<RawImage>(find.byType(RawImage)).image!.width, 2);
      await tester.pumpWidget(view('B', 'https://example.test/b'));
      expect(find.byType(RawImage), findsNothing);
      expect(
        find.byKey(const ValueKey('profile-avatar-initials')),
        findsOneWidget,
      );
      expect(find.text('B'), findsOneWidget);
      next.ready.complete(ImageInfo(image: nextImage));
      await tester.pumpAndSettle();
      expect(tester.widget<RawImage>(find.byType(RawImage)).image!.width, 3);
      await tester.pumpWidget(view('B', null));
      expect(
        find.byKey(const ValueKey('profile-avatar-initials')),
        findsOneWidget,
      );
      expect(find.text('B'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    },
  );
}
