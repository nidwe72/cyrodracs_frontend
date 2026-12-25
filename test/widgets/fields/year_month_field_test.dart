import 'package:cyrodracs_frontend/core/text.dart' as core;
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/year_month_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'field_test_support.dart';

void main() {
  final field = find.byType(YearMonthField);

  testWidgets('value in: cut to YYYY-MM', (tester) async {
    await pumpField(tester, YearMonthField(model: ValueModel<String?>('2024-05-17'), label: label('Released')));
    expect(fieldText(tester, field), '2024-05');
  });

  testWidgets('value out: a complete year-month counts; clear writes null', (tester) async {
    final model = ValueModel<String?>(null);
    await pumpField(tester, YearMonthField(model: model, label: label('Released')));
    await tester.enterText(field, '2024-0');
    expect(model.value, isNull);
    await tester.enterText(field, '2024-06');
    expect(model.value, '2024-06');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.clear));
    await tester.pump();
    expect(model.value, isNull);
  });

  testWidgets('"Use YYYY-MM" when the form validates', (tester) async {
    await pumpField(tester, YearMonthField(model: ValueModel<String?>(null), label: label('Released')));
    await tester.enterText(field, '24-6');
    Form.of(tester.element(field)).validate();
    await tester.pump();
    expect(find.text('Use YYYY-MM'), findsOneWidget);
  });

  testWidgets('focus: Tab moves into the field', (tester) async {
    await pumpField(tester, YearMonthField(model: ValueModel<String?>(null), label: label('Released')));
    await tabInto(tester);
    expect(focusInside(tester, field), isTrue);
  });

  testWidgets('read-only: disabled, no picker', (tester) async {
    await pumpField(
        tester, YearMonthField(model: ValueModel<String?>('2024-05', readOnly: true), label: label('Released')));
    expect(fieldEnabled(tester, field), isFalse);
    await tester.tap(find.byIcon(Icons.calendar_today), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('message: shown', (tester) async {
    await pumpField(
        tester,
        YearMonthField(
            model: ValueModel<String?>(null, message: const core.Text.literal('Too early.')),
            label: label('Released')));
    expect(find.text('Too early.'), findsOneWidget);
  });
}
