import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/foundation/presentation/foundation_screen.dart';
import '../../features/splash/presentation/splash_screen.dart';

abstract final class AppRoutes {
  static const splashName = 'splash';
  static const splashPath = '/splash';
  static const foundationName = 'foundation';
  static const foundationPath = '/foundation';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: AppRoutes.splashPath,
    routes: [
      GoRoute(
        name: AppRoutes.splashName,
        path: AppRoutes.splashPath,
        builder: (context, state) => SplashScreen(
          onCompleted: () => context.goNamed(AppRoutes.foundationName),
        ),
      ),
      GoRoute(
        name: AppRoutes.foundationName,
        path: AppRoutes.foundationPath,
        builder: (context, state) => const FoundationScreen(),
      ),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});
