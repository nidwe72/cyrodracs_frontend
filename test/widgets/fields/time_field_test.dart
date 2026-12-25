import 'package:cyrodracs_frontend/core/text.dart' as core;
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/time_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'field_test_support.dart';

void main() {
  final field = find.byType(TimeField);

  testWidgets('value in: shown as "09:45"', (tester) async {
    await pumpField(tester, TimeField(model: ValueModel<String?>('2024-03-10T09:45'), label: label('Start')));
    expect(fieldText(tester, field), '09:45');
  });

  testWidgets('value out: picked in the dialog', (tester) async {
    final model = ValueModel<String?>(null);
    await pumpField(tester, TimeField(model: model, label: label('Start')));
    await tester.tap(field);
    await tester.pumpAndSettle();
    await pickInDialog(tester);
    expect(model.value, matches(RegExp(r'^\d{2}:\d{2}$')));
    expect(fieldText(tester, field), isNotEmpty);
  });

  testWidgets('value out: the clear button writes null', (tester) async {
    final model = ValueModel<String?>('2024-03-10T09:45');
    await pumpField(tester, TimeField(model: model, label: label('Start')));
    await tester.tap(find.byIcon(Icons.clear));
    await tester.pump();
    expect(model.value, isNull);
    expect(fieldText(tester, field), '');
  });

  testWidgets('focus: Tab moves into the field', (tester) async {
    await pumpField(tester, TimeField(model: ValueModel<String?>(null), label: label('Start')));
    await tabInto(tester);
    expect(focusInside(tester, field), isTrue);
  });

  testWidgets('read-only: disabled, no clear button, no picker', (tester) async {
    await pumpField(tester, TimeField(model: ValueModel<String?>('2024-03-10T09:45', readOnly: true), label: label('Start')));
    expect(fieldEnabled(tester, field), isFalse);
    expect(find.byIcon(Icons.clear), findsNothing);
    await tester.tap(field, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('message: shown', (tester) async {
    await pumpField(
        tester,
        TimeField(
            model: ValueModel<String?>(null, message: const core.Text.literal('Not allowed.')),
            label: label('Start')));
    expect(find.text('Not allowed.'), findsOneWidget);
  });
}

/// Confirms the time dialog (the time it starts with).
Future<void> pickInDialog(WidgetTester tester) async {
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}
