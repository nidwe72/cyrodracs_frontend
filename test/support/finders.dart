import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Finds the widget wrapped by `testId(id, …)`.
Finder byTestId(String id) => find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.identifier == id,
    description: 'testId $id');
