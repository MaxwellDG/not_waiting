import 'package:flutter/material.dart';

/// Shows an error snackbar whose message text is selectable and supports
/// right-click / long-press context menu (Copy, Select All, etc.).
void showErrorSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      backgroundColor: Colors.red.shade700,
      duration: const Duration(seconds: 6),
      behavior: SnackBarBehavior.floating,
      content: SelectableText(
        message,
        style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.4),
      ),
    ),
  );
}
