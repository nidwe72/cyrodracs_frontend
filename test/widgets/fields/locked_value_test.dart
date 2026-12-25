import 'package:cyrodracs_frontend/widgets/fields/locked_value.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/finders.dart';
import 'field_test_support.dart';

/// A locked value (display): text with a lock, parts `.locked` and `.value`.
void main() {
  testWidgets('shows label, text and lock; parts named from the base', (tester) async {
    await pumpField(tester, LockedValue(label: label('Producer'), text: 'Nikon', testIdBase: 'field.f.producer'));
    expect(find.text('Producer'), findsOneWidget);
    expect(find.descendant(of: byTestId('field.f.producer.value'), matching: find.text('Nikon')), findsOneWidget);
    expect(find.descendant(of: byTestId('field.f.producer.locked'), matching: find.byIcon(Icons.lock)),
        findsOneWidget);
  });

  testWidgets('not focusable, not editable', (tester) async {
    await pumpField(tester, LockedValue(label: label('Producer'), text: 'Nikon'));
    expect(find.byType(EditableText), findsOneWidget, reason: 'only the field before it');
  });

  testWidgets('a missing record in the error colour', (tester) async {
    await pumpField(tester, LockedValue(label: label('Producer'), text: '(record 7 not found)', missing: true));
    final text = tester.widget<Text>(find.text('(record 7 not found)'));
    expect(text.style!.color, Theme.of(tester.element(find.byType(LockedValue))).colorScheme.error);
  });
}
