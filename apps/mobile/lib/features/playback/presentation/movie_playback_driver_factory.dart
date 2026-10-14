import 'movie_playback_driver.dart';
import 'movie_playback_driver_native.dart'
    if (dart.library.js_interop) 'movie_playback_driver_web.dart'
    as platform;

MoviePlaybackDriver createPlatformMoviePlaybackDriver(Uri uri) =>
    platform.createPlatformMoviePlaybackDriver(uri);
