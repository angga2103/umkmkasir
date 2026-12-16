import 'package:flutter/material.dart';

class SnackbarHelper {
  SnackbarHelper._();

  static void showSuccess(BuildContext context, String message) {
    _show(context, message, const Color(0xFF16A34A), Icons.check_circle_outline);
  }

  static void showError(BuildContext context, String message) {
    _show(context, message, const Color(0xFFDC2626), Icons.error_outline);
  }

  static void showWarning(BuildContext context, String message) {
    _show(context, message, const Color(0xFFD97706), Icons.warning_amber_rounded);
  }

  static void _show(
    BuildContext context,
    String message,
    Color bgColor,
    IconData icon,
  ) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: bgColor,
          duration: const Duration(milliseconds: 2600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          content: Row(
            children: [
              Icon(icon, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }
}
