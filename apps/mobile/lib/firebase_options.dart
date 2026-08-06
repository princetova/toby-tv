// Generated from the existing registered Firebase Web and Android apps.
// Firebase client identifiers are configuration values, not Admin credentials.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

abstract final class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    if (defaultTargetPlatform == TargetPlatform.android) return android;
    throw UnsupportedError(
      'Firebase is configured for TOBY TV Web and Android.',
    );
  }

  static const web = FirebaseOptions(
    apiKey: "AIzaSyASUjzgXvILFyGPManMs6rf9o4Am1CbqJs",
    appId: "1:426505902524:web:5b5e436bb9755874c633b9",
    messagingSenderId: "426505902524",
    projectId: "toby-tv-development",
    authDomain: "toby-tv-development.firebaseapp.com",
    storageBucket: "toby-tv-development.firebasestorage.app",
  );

  static const android = FirebaseOptions(
    apiKey: "AIzaSyAkpZl9je3_PuZabzJbYv4bi-x9_8RrVVc",
    appId: "1:426505902524:android:6b5de7b8de80a872c633b9",
    messagingSenderId: "426505902524",
    projectId: "toby-tv-development",
    storageBucket: "toby-tv-development.firebasestorage.app",
  );
}
