import 'package:flutter/widgets.dart';

import 'profile_artwork_image_stub.dart'
    if (dart.library.io) 'profile_artwork_image_io.dart'
    as platform;

ImageProvider<Object>? profileArtworkLocalImage(String? path) =>
    platform.profileArtworkLocalImage(path);
