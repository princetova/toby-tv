import 'package:flutter/services.dart';

import 'movie_share_ports.dart';

class MethodChannelNativeShareGateway implements NativeShareGateway {
  const MethodChannelNativeShareGateway();

  static const channel = MethodChannel('toby_tv/share');

  @override
  Future<void> shareImage({required String path, required String text}) =>
      channel.invokeMethod<void>('shareImage', {
        'path': path,
        'mimeType': 'image/png',
        'text': text,
      });
}
