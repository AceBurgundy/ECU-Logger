// ECU = Electronic Control Unit
// OBD = On-Board Diagnostics
import 'dart:ui';
import 'package:flutter/material.dart';

/// Displays a modal dialog with a glassmorphism blurred backdrop.
Future<T?> showGlassDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color barrierColor = const Color(0x66000000),
  double blurSigma = 8.0,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierColor: barrierColor,
    builder: (BuildContext dialogContext) {
      return BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: builder(dialogContext),
      );
    },
  );
}
