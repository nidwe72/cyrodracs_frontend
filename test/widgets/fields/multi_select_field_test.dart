import 'package:cyrodracs_frontend/core/text.dart' as core;
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/multi_select_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/finders.dart';
import 'field_test_support.dart';

void main() {
  final field = find.byType(MultiSelectField);
  const options = ['a', 'b', 'c'];

  testWidgets('value in: the chosen options as chips', (tester) async {
    await pumpField(tester, MultiSelectField(model: ValueModel(['a', 'c']), label: label('Tags'), options: options));
    expect(find.widgetWithText(Chip, 'a'), findsOneWidget);
    expect(find.widgetWithText(Chip, 'c'), findsOneWidget);
    expect(find.byType(Chip), findsNWidgets(2));
  });

  testWidgets('value out: ticked in the dialog, confirmed with OK; Cancel keeps it', (tester) async {
    final model = ValueModel<List<String>>(['a']);
    await pumpField(tester, MultiSelectField(model: model, label: label('Tags'), options: options));
    await tester.tap(field);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'b'));
    await tester.pump();
    await tester.tap(byTestId('dialog.cancel'));
    await tester.pumpAndSettle();
    expect(model.value, ['a']);
    await tester.tap(field);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'b'));
    await tester.pump();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(model.value, ['a', 'b']);
  });

  testWidgets('focus: opened by a click, not a stop of Tab', (tester) async {
    await pumpField(tester, MultiSelectField(model: ValueModel(<String>[]), label: label('Tags'), options: options));
    await tabInto(tester);
    expect(focusInside(tester, field), isFalse);
  });

  testWidgets('read-only: no dialog', (tester) async {
    await pumpField(tester,
        MultiSelectField(model: ValueModel(['a'], readOnly: true), label: label('Tags'), options: options));
    await tester.tap(field);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('message: shown', (tester) async {
    await pumpField(
        tester,
        MultiSelectField(
            model: ValueModel(<String>[], message: const core.Text.literal('At least one.')),
            label: label('Tags'),
            options: options));
    expect(find.text('At least one.'), findsOneWidget);
  });
}
