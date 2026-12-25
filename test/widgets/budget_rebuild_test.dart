import 'package:cyrodracs_frontend/widgets/fields/field_model.dart';
import 'package:cyrodracs_frontend/widgets/grid/form_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart' as widgets show debugOnRebuildDirtyWidget;
import 'package:flutter_test/flutter_test.dart';

import '../support/budget_form.dart';
import '../support/finders.dart';

/// The rebuild budget (widgetLibrary.md WG9.4; phase WB4b2): a keystroke
/// in a 40-field form with a 200-row table redraws only the changed field,
/// within one frame. A rebuild counter (Flutter's debugOnRebuildDirtyWidget)
/// counts every widget built after the keystroke and files it under the
/// nearest test ID above it: a field `field.<form>.<element>`, the table,
/// or the rest of the form. Widgets outside the form (the text field's
/// selection handles in the overlay) belong to the field being edited.
void main() {
  testWidgets('a keystroke in a 40-field form with a 200-row table redraws only its field, in one frame',
      (tester) async {
    await pumpBudgetForm(tester);
    await tester.pumpAndSettle();
    final box = find.descendant(of: byTestId('field.$budgetForm.f00'), matching: find.byType(EditableText));
    await tester.showKeyboard(box); // the user is in the field
    await tester.pumpAndSettle();

    final perField = <String, int>{};
    final fieldWidgets = <String, int>{};
    var inTable = 0, restOfForm = 0, total = 0;
    final fieldId = RegExp('^field\\.$budgetForm\\.f\\d\\d\$');
    widgets.debugOnRebuildDirtyWidget = (element, builtOnce) {
      total++;
      String? field;
      var table = element.widget is FormGrid, form = false;
      element.visitAncestorElements((a) {
        final w = a.widget;
        if (w is FormGrid) table = true;
        if (w is Semantics) {
          final id = w.properties.identifier;
          if (id != null && field == null && fieldId.hasMatch(id)) field = id;
          if (id == 'form.$budgetForm') {
            form = true;
            return false;
          }
        }
        return true;
      });
      if (table) {
        inTable++;
      } else if (field != null) {
        perField[field!] = (perField[field!] ?? 0) + 1;
        if (element.widget is FieldWidget) fieldWidgets[field!] = (fieldWidgets[field!] ?? 0) + 1;
      } else if (form) {
        restOfForm++;
      }
    };
    addTearDown(() => widgets.debugOnRebuildDirtyWidget = null);

    await tester.enterText(box, 'value 0x');
    await tester.pump(); // the frame after the keystroke
    final firstFrame = total;
    await tester.pump(const Duration(milliseconds: 16)); // and the next one
    widgets.debugOnRebuildDirtyWidget = null;

    // ignore: avoid_print
    print('rebuild budget (WG9.4): a keystroke rebuilt $firstFrame widgets in its frame '
        '(field f00 ${perField['field.$budgetForm.f00'] ?? 0}, other fields '
        '${perField.length - (perField.containsKey('field.$budgetForm.f00') ? 1 : 0)}, '
        'table $inTable, rest of the form $restOfForm), the next frame ${total - firstFrame}');

    expect(perField.keys, ['field.$budgetForm.f00'], reason: 'only the changed field redraws');
    expect(fieldWidgets, {'field.$budgetForm.f00': 1}, reason: 'its field widget once');
    expect(inTable, 0, reason: 'the table of $budgetRowCount rows does not redraw');
    expect(restOfForm, 0, reason: 'nothing else of the form redraws');
    expect(total - firstFrame, 0, reason: 'the redraw is done within one frame');
    expect(find.descendant(of: byTestId('field.$budgetForm.f00'), matching: find.text('value 0x')),
        findsOneWidget);
  });
}
