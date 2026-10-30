import 'package:flutter/material.dart';

const _errorSurfaceBackground = Color(0xFF02050A);
const _errorSurfaceAccent = Color(0xFF168CFF);

/// Replaces Flutter's diagnostic red screen with a safe TOBY TV surface.
///
/// Flutter still reports the original exception through [FlutterError]; this
/// only changes what is painted if a widget fails to build for a frame.
void installTobyErrorSurface() {
  ErrorWidget.builder = buildTobyErrorSurface;
}

Widget buildTobyErrorSurface(FlutterErrorDetails details) {
  return const TobyErrorSurface();
}

class TobyErrorSurface extends StatelessWidget {
  const TobyErrorSurface({super.key});

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      key: ValueKey('toby-error-surface'),
      color: _errorSurfaceBackground,
      child: Center(
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Padding(
            padding: EdgeInsets.all(12),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'TOBY TV',
                style: TextStyle(
                  color: _errorSurfaceAccent,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2.4,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
