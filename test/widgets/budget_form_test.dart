import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/budget_form.dart';
import '../support/finders.dart';

/// Smoke test of the budget form (widgetLibrary.md WG9.4; phase WB4a-0):
/// 40 fields and a table of 200 rows pump on the fake link, and a
/// keystroke in one field changes only that value. The rebuild-counter
/// budget comes on top in WB4b2.
void main() {
  testWidgets('40 fields and a table of 200 rows pump; a keystroke changes one value', (tester) async {
    Map<String, dynamic>? last;
    final link = await pumpBudgetForm(tester, onValuesChanged: (v) => last = v);
    expect(tester.takeException(), isNull);
    expect(byTestId('field.$budgetForm.f00'), findsOneWidget);
    expect(byTestId('field.$budgetForm.f39'), findsOneWidget);
    expect(find.text('($budgetRowCount)'), findsOneWidget, reason: 'the table has all its rows');
    expect(link.calls.map((c) => c.operationName),
        ['ColumnFilterMetadata', 'GridData', 'Evaluate', 'CheckDataForm']);

    final before = budgetValues();
    final box = find.descendant(of: byTestId('field.$budgetForm.f00'), matching: find.byType(EditableText));
    await tester.enterText(box, 'value 0x');
    await tester.pump();
    expect(last, isNotNull);
    expect(last!['f00'], 'value 0x');
    for (final k in before.keys.where((k) => k != 'f00')) {
      expect(last![k], before[k], reason: '$k unchanged');
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
