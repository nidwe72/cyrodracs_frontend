import 'package:flutter/material.dart';

import '../../core/text.dart' as core;
import '../../theme/field_colors.dart';
import 'field_ids.dart';

/// A value the user cannot change, shown with a lock: plain text, not a
/// disabled input, so screen readers and tests can read it. Parts
/// `<base>.locked` (the lock) and `<base>.value` (the text). [missing]:
/// the value names a record that does not exist (shown in the error
/// colour).
class LockedValue extends StatelessWidget {
  /// Creates a locked value showing [text] under [label].
  const LockedValue({
    super.key,
    required this.label,
    required this.text,
    this.testIdBase,
    this.missing = false,
  });

  /// The field label.
  final core.Text label;
  /// The value as text.
  final String text;
  /// The base test ID the parts are named from.
  final String? testIdBase;
  /// The value names a record that does not exist.
  final bool missing;

  @override
  Widget build(BuildContext context) {
    final colors = FieldColors.of(context);
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label.resolve(),
        suffixIcon: partTestId(testIdBase, 'locked', Icon(Icons.lock, size: 16, color: colors.lockIcon)),
        enabled: false,
      ),
      child: partTestId(testIdBase, 'value', Text(text,
          style: TextStyle(color: missing ? colors.error : colors.disabledText, fontSize: 16))),
    );
  }
}
