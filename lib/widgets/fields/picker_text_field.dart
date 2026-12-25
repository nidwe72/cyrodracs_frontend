import 'package:flutter/material.dart';

/// The text field of the date, time, date-time and date-range fields:
/// read-only, opens the picker when tapped, with a clear button while it
/// holds a value. [enabled] false: no picker, no clear button.
class PickerTextField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final IconData icon;
  final VoidCallback onPick;
  final VoidCallback onClear;
  final bool? enabled;
  final String? errorText;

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
