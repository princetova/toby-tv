import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/messaging/data/message_image_upload.dart';

final class _Photo extends PlatformFile {
  _Photo(this.name, this.bytes);
  @override
  final String name;
  Uint8List bytes;
  @override
  Uri get uri => Uri.parse('blob:https://local.test/private-reference');
  @override
  Never get xFile => throw UnsupportedError('not needed for byte preparation');
  @override
  Future<int> length() async => bytes.length;
  @override
  Future<Uint8List> readAsBytes() async => bytes;
  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(bytes);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  );
  test(
    'batch retains valid and failed previews; retry preserves selection order',
    () async {
      final broken = _Photo('screenshot.PNG', Uint8List.fromList([1, 2, 3]));
      final events = <Map<String, Object?>>[];
      final picker = DevicePrivateMessageImagePicker(
        selectFiles: () async => [
          _Photo('first.png', png),
          broken,
          _Photo('last.png', png),
        ],
        onDiagnostic: events.add,
      );
      final staged = await picker.pickMany();
      expect(staged, everyElement(isA<PreparedPrivateMessageImage>()));
      expect(staged.first.isPreparationPending, isTrue);
      expect(staged.first.bytes, isNotEmpty);
      final selected = <PreparedPrivateMessageImage>[];
      for (final image in staged) {
        selected.add(
          await (image.completePreparation?.call() ?? Future.value(image)),
        );
      }
      expect(selected.length, 3);
      expect(selected.first.preparationError, isNull);
      expect(selected[1].preparationError, contains('decode/normalize'));
      expect(selected[1].bytes, isEmpty);
      expect(selected.last.preparationError, isNull);
      final brokenEvent = events.firstWhere(
        (event) => event['filename'] == 'screenshot.PNG',
      );
      expect(brokenEvent['stage'], 'decode/normalize');
      expect(brokenEvent['exception'], isNotNull);
      expect(jsonEncode(events), isNot(contains('blob:')));
      broken.bytes = png;
      final retry = await selected[1].retryPreparation!();
      expect(retry.preparationError, isNull);
      expect(retry.sourceName, 'screenshot.PNG');
      expect(events.last['mime'], 'image/png');
      expect(events.last['width'], 1);
    },
  );
  test('more than ten photos rejects the entire picker result', () async {
    final picker = DevicePrivateMessageImagePicker(
      selectFiles: () async =>
          List.generate(11, (index) => _Photo('$index.png', png)),
    );
    await expectLater(
      picker.pickMany(),
      throwsA(isA<MessageImageUploadFailure>()),
    );
  });
}
