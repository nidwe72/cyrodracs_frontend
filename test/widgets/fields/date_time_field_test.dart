import 'package:cyrodracs_frontend/core/text.dart' as core;
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/date_time_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'field_test_support.dart';

void main() {
  final field = find.byType(DateTimeField);

  testWidgets('value in: shown as "2024-03-10 09:45"', (tester) async {
    await pumpField(tester, DateTimeField(model: ValueModel<String?>('2024-03-10T09:45:00'), label: label('Taken')));
    expect(fieldText(tester, field), '2024-03-10 09:45');
  });

  testWidgets('value out: picked in the dialog', (tester) async {
    final model = ValueModel<String?>(null);
    await pumpField(tester, DateTimeField(model: model, label: label('Taken')));
    await tester.tap(field);
    await tester.pumpAndSettle();
    await pickInDialog(tester);
    expect(model.value, matches(RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$')));
    expect(fieldText(tester, field), isNotEmpty);
  });

  testWidgets('value out: the clear button writes null', (tester) async {
    final model = ValueModel<String?>('2024-03-10T09:45:00');
    await pumpField(tester, DateTimeField(model: model, label: label('Taken')));
    await tester.tap(find.byIcon(Icons.clear));
    await tester.pump();
    expect(model.value, isNull);
    expect(fieldText(tester, field), '');
  });

  testWidgets('focus: Tab moves into the field', (tester) async {
    await pumpField(tester, DateTimeField(model: ValueModel<String?>(null), label: label('Taken')));
    await tabInto(tester);
    expect(focusInside(tester, field), isTrue);
  });

  testWidgets('read-only: disabled, no clear button, no picker', (tester) async {
    await pumpField(tester, DateTimeField(model: ValueModel<String?>('2024-03-10T09:45:00', readOnly: true), label: label('Taken')));
    expect(fieldEnabled(tester, field), isFalse);
    expect(find.byIcon(Icons.clear), findsNothing);
    await tester.tap(field, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('message: shown', (tester) async {
    await pumpField(
        tester,
        DateTimeField(
            model: ValueModel<String?>(null, message: const core.Text.literal('Not allowed.')),
            label: label('Taken')));
    expect(find.text('Not allowed.'), findsOneWidget);
  });
}

/// Confirms the date dialog, then the time dialog.
Future<void> pickInDialog(WidgetTester tester) async {
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}
