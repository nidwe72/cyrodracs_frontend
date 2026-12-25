import 'package:cyrodracs_frontend/core/text.dart' as core;
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/date_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'field_test_support.dart';

// The calendar dialog (date_picker_plus) is not drawn here: it overflows
// with the test font in a widget test.
void main() {
  final field = find.byType(DateField);

  testWidgets('value in: shown as "2024-03-10"', (tester) async {
    await pumpField(tester, DateField(model: ValueModel<String?>('2024-03-10'), label: label('Bought')));
    expect(fieldText(tester, field), '2024-03-10');
  });

  testWidgets('value out: the clear button writes null', (tester) async {
    final model = ValueModel<String?>('2024-03-10');
    await pumpField(tester, DateField(model: model, label: label('Bought')));
    await tester.tap(find.byIcon(Icons.clear));
    await tester.pump();
    expect(model.value, isNull);
    expect(fieldText(tester, field), '');
  });

  testWidgets('focus: Tab moves into the field', (tester) async {
    await pumpField(tester, DateField(model: ValueModel<String?>(null), label: label('Bought')));
    await tabInto(tester);
    expect(focusInside(tester, field), isTrue);
  });

  testWidgets('read-only: disabled, no clear button, no picker', (tester) async {
    await pumpField(tester, DateField(model: ValueModel<String?>('2024-03-10', readOnly: true), label: label('Bought')));
    expect(fieldEnabled(tester, field), isFalse);
    expect(find.byIcon(Icons.clear), findsNothing);
    await tester.tap(field, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('message: shown', (tester) async {
    await pumpField(
        tester,
        DateField(
            model: ValueModel<String?>(null, message: const core.Text.literal('Not allowed.')),
            label: label('Bought')));
    expect(find.text('Not allowed.'), findsOneWidget);
  });
}
