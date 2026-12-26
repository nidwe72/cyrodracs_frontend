// The display widgets' core part (widgetLibrary.md WG8.1, WG9.1, phase
// WB6): the tone (which colour role a display widget is drawn in) and the
// renderer (how a value becomes the text it shows, WG4.2). Pure Dart
// (WG3.1); the widgets are in `lib/widgets/display/`.

import 'template.dart';

/// The colour role of a display widget (Alert, Badge, Chip, Card, status
/// dot): the design tokens' roles (WG9.3). The configuration stores it as
/// the element's `DisplayTone` (`WARNING`); none = [neutral].
enum DisplayTone {
  /// No colour role: the plain look.
  neutral,
  /// The primary colour role.
  primary,
  /// The success colour role.
  success,
  /// The warning colour role.
  warning,
  /// The error colour role.
  error;

  /// The tone of a configured value (`WARNING` or `warning`); null or an
  /// unknown value gives [neutral].
  static DisplayTone parse(String? raw) {
    final name = raw?.toLowerCase();
    for (final t in values) {
      if (t.name == name) return t;
    }
    return neutral;
  }
}

/// How a display widget turns its value into text (WG4.2): the same value
/// drawn as an Alert or a Badge differs only in its renderer.
typedef DisplayRenderer = String Function(Object? value);

/// The plain renderer: a list joined by ", ", a whole double without
/// ".0", nothing for no value (as a locked value shows it).
String plainDisplay(Object? value) {
  if (value == null) return '';
  if (value is List) return value.map(plainDisplay).join(', ');
  if (value is double && value == value.truncateToDouble()) return value.toInt().toString();
  return value.toString();
}

/// A renderer from a record template (the core's subset, WG4.6): a record
/// (a map) fills the placeholders by name; any other value is `{{value}}`.
DisplayRenderer templateDisplay(String template) => (value) => value is Map
    ? renderTemplate(template, value.cast<String, Object?>())
    : renderTemplate(template, {'value': value});
