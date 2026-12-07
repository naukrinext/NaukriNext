import 'package:flutter/material.dart';
import '../../app/theme/naukri_colors.dart';

/// Root messenger key so SnackBars never rely on a transient dialog or
/// rebuilding route context.
final GlobalKey<ScaffoldMessengerState> rootScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

void showAppSnackBar(
  String message, {
  bool isError = false,
  BuildContext? fallbackContext,
}) {
  final snack = SnackBar(
    content: Text(message),
    backgroundColor: isError ? NaukriColors.rose : null,
  );
  final state = rootScaffoldMessengerKey.currentState;
  if (state != null) {
    state
      ..hideCurrentSnackBar()
      ..showSnackBar(snack);
    return;
  }
  if (fallbackContext != null && fallbackContext.mounted) {
    ScaffoldMessenger.maybeOf(fallbackContext)
      ?..hideCurrentSnackBar()
      ..showSnackBar(snack);
  }
}
