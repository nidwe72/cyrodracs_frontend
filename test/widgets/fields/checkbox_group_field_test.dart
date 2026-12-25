import 'package:cyrodracs_frontend/core/text.dart' as core;
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/checkbox_group_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'field_test_support.dart';

void main() {
  final field = find.byType(CheckboxGroupField);
  const options = ['a', 'b'];
  bool ticked(WidgetTester tester, String o) =>
      tester.widget<CheckboxListTile>(find.widgetWithText(CheckboxListTile, o)).value!;

  testWidgets('value in: ticked boxes; a stored value no longer an option stays', (tester) async {
    await pumpField(tester, CheckboxGroupField(model: ValueModel(['b', 'x']), label: label('Days'), options: options));
    expect(ticked(tester, 'a'), isFalse);
    expect(ticked(tester, 'b'), isTrue);
    expect(ticked(tester, 'x'), isTrue);
  });

  testWidgets('value out: each click writes the list', (tester) async {
    final model = ValueModel<List<String>>([]);
    await pumpField(tester, CheckboxGroupField(model: model, label: label('Days'), options: options));
    await tester.tap(find.widgetWithText(CheckboxListTile, 'a'));
    await tester.pump();
    expect(model.value, ['a']);
    await tester.tap(find.widgetWithText(CheckboxListTile, 'a'));
    await tester.pump();
    expect(model.value, isEmpty);
  });

  testWidgets('focus: Tab moves into the group', (tester) async {
    await pumpField(tester, CheckboxGroupField(model: ValueModel(<String>[]), label: label('Days'), options: options));
    await tabInto(tester);
    expect(focusInside(tester, field), isTrue);
  });

  testWidgets('read-only: no changes', (tester) async {
    final model = ValueModel(['a'], readOnly: true);
    await pumpField(tester, CheckboxGroupField(model: model, label: label('Days'), options: options));
    await tester.tap(find.widgetWithText(CheckboxListTile, 'b'));
    await tester.pump();
    expect(model.value, ['a']);
    expect(ticked(tester, 'b'), isFalse);
  });

  testWidgets('message: shown', (tester) async {
    await pumpField(
        tester,
        CheckboxGroupField(
            model: ValueModel(<String>[], message: const core.Text.literal('Pick a day.')),
            label: label('Days'),
            options: options));
    expect(find.text('Pick a day.'), findsOneWidget);
  });
}
