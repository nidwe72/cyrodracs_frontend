import 'package:flutter/widgets.dart';

import '../test_id.dart';

/// The one way a field widget names its parts (widgetLibrary.md WG9.2):
/// the renderer gives the widget its base ID (`field.<form>.<element>`,
/// `testing.md` T4.2); the widget adds a part suffix (`.search`, `.up`,
/// `.year.2024`, …) only through this helper. Without a base (a widget
/// outside a form) the part gets no test ID.
Widget partTestId(String? base, String part, Widget child, {bool keyed = false}) =>
    base == null ? child : testId(partId(base, part), child, keyed: keyed);

/// The test ID of part [part] of the field with base ID [base].
String partId(String base, String part) => '$base.$part';
