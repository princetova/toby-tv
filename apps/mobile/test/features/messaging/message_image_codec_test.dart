import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/messaging/data/message_image_upload.dart';
import 'package:toby_tv/features/profile/data/profile_avatar_upload.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fixtures = <String, String>{
    'PNG':
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    'WebP': 'UklGRiIAAABXRUJQVlA4IBYAAAAwAQCdASoBAAEADsD+JaQAA3AAAAAA',
    'JPEG':
        '/9j/4AAQSkZJRgABAQEAYABgAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAACAAMDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDwBmZ2LMxZmOSSckmiiilHZGlX+JL1P//Z',
  };
  for (final fixture in fixtures.entries) {
    test(
      '${fixture.key} decodes on native and Web into metadata-free PNG',
      () async {
        final result = await normalizePrivateMessageImage(
          base64Decode(fixture.value),
        );
        expect(result.width, greaterThan(0));
        expect(result.height, greaterThan(0));
        expect(privateMessageImageMime(result.bytes), 'image/png');
        expect(
          result.bytes.length,
          lessThanOrEqualTo(privateMessageImageMaxBytes),
        );
      },
    );
  }
  for (final size in [(120, 240), (240, 120), (120, 120)]) {
    test(
      'profile and message codecs preserve ${size.$1}:${size.$2} aspect ratio',
      () async {
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder).drawRect(
          ui.Rect.fromLTWH(0, 0, size.$1.toDouble(), size.$2.toDouble()),
          ui.Paint()..color = const ui.Color(0xFF0068A8),
        );
        final picture = recorder.endRecording();
        final image = await picture.toImage(size.$1, size.$2);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        picture.dispose();
        final source = data!.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        final message = await normalizePrivateMessageImage(source);
        expect(
          message.width / message.height,
          closeTo(size.$1 / size.$2, 0.01),
        );
        final avatarBytes = await resizeProfilePhoto(source);
        final codec = await ui.instantiateImageCodec(avatarBytes);
        final avatar = (await codec.getNextFrame()).image;
        expect(avatar.width / avatar.height, closeTo(size.$1 / size.$2, 0.01));
        avatar.dispose();
        codec.dispose();
      },
    );
  }
  test(
    'corrupt image fails instead of yielding a partial prepared image',
    () async {
      await expectLater(
        normalizePrivateMessageImage(Uint8List.fromList([1, 2, 3])),
        throwsA(anything),
      );
    },
  );
}
