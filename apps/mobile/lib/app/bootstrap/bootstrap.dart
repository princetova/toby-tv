import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../firebase_options.dart';
import '../app.dart';
import '../presentation/app_error_surface.dart';

Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  installTobyErrorSurface();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  runApp(const ProviderScope(child: TobyTvApp()));
}
