import 'package:flutter/material.dart';

/// The text field of the date, time, date-time and date-range fields:
/// read-only, opens the picker when tapped, with a clear button while it
/// holds a value. [enabled] false: no picker, no clear button.
class PickerTextField extends StatelessWidget {
  /// The field label.
  final String label;
  /// The controller holding the shown text.
  final TextEditingController controller;
  /// The icon that opens the picker.
  final IconData icon;
  /// Opens the picker.
  final VoidCallback onPick;
  /// Clears the value.
  final VoidCallback onClear;
  /// False: no picker, no clear button.
  final bool? enabled;
  /// The error shown under the field.
  final String? errorText;

  /// Creates the picker's text field.
  const PickerTextField({
    super.key,
    required this.label,
    required this.controller,
    required this.icon,
    required this.onPick,
    required this.onClear,
    this.enabled,
    this.errorText,
  });

  @override
  Widget build(BuildContext context) {
    final off = enabled == false;
    return TextFormField(
      controller: controller,
      readOnly: true,
      enabled: enabled,
      onTap: onPick,
      decoration: InputDecoration(
        labelText: label,
        errorText: errorText,
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (controller.text.isNotEmpty && !off)
              IconButton(icon: const Icon(Icons.clear, size: 18), onPressed: onClear),
            Icon(icon, size: 18),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}
