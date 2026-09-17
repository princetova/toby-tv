import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _enabled = bool.fromEnvironment('TOBY_UI_CAPTURE');
const _key = ValueKey('whole-screen-review');

Widget captureBuilder(BuildContext context, Widget? child) {
  if (!_enabled) return child!;
  final base = Theme.of(context);
  return RepaintBoundary(
    key: _key,
    child: Theme(
      data: base.copyWith(
        textTheme: base.textTheme.apply(fontFamilyFallback: ['Segoe UI Emoji']),
      ),
      child: child!,
    ),
  );
}

void prepareUiCapture(WidgetTester tester) {
  if (!_enabled) return;
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(393, 852);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

/// Opt-in review artifacts, not brittle pixel assertions or production code.
Future<void> captureUi(WidgetTester tester, String name) async {
  if (!_enabled) return;
  await tester.runAsync(() async {
    // Golden tests normally use Ahem. Load real fonts for human review only.
    final sdk = Platform.environment['FLUTTER_ROOT'];
    if (sdk == null) {
      throw StateError('FLUTTER_ROOT is needed for UI captures.');
    }
    final directory = '$sdk/bin/cache/artifacts/material_fonts';
    final text = FontLoader('Roboto');
    for (final weight in ['regular', 'medium', 'bold']) {
      text.addFont(
        File(
          '$directory/roboto-$weight.ttf',
        ).readAsBytes().then(ByteData.sublistView),
      );
    }
    await text.load();
    final emoji = File('${Platform.environment['WINDIR']}/Fonts/seguiemj.ttf');
    if (await emoji.exists()) {
      await (FontLoader(
        'Segoe UI Emoji',
      )..addFont(emoji.readAsBytes().then(ByteData.sublistView))).load();
    }
    await (FontLoader('MaterialIcons')..addFont(
          File(
            '$directory/materialicons-regular.otf',
          ).readAsBytes().then(ByteData.sublistView),
        ))
        .load();
  });
  await tester.pumpAndSettle();
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_key));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final directory = Directory(
        '../../outputs/corrective-pass-v3-20260917/screens',
      );
      await directory.create(recursive: true);
      await File(
        '${directory.path}/$name.png',
      ).writeAsBytes(data!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}
