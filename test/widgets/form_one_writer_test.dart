// One field, one writer (formDesigner.md DS4.20; FD61 B, FD65 A; phase
// D2b, b15): two Inputs on one binding; the evaluation names the first shown
// one as the writer of the second, which is drawn read-only with "edited in
// another place" (the server decides, recomputed with every evaluation).
import 'package:flutter_test/flutter_test.dart';

import '../support/finders.dart';
import '../support/form_harness.dart';

void main() {
  testWidgets('the second Input on a value is read-only while the first is shown', (tester) async {
    Map<String, dynamic>? backend(String op, Map<String, dynamic> vars) {
      if (op != 'Evaluate') return null;
      return {
        'evaluateDataForm': {
          'elements': [
            {'key': 'capacity', 'value': {'visible': true}},
            {'key': 'capacity2', 'value': {'visible': true, 'writtenBy': 'capacity'}},
          ]
        }
      };
    }

    await pumpForm(tester, [
      element('capacity', 'INPUT_STRING', binding: 'capacity'),
      element('capacity2', 'INPUT_STRING', binding: 'capacity'),
    ], handler: backend, initialValues: {'capacity': '40', 'capacity2': '40'});

    expect(byTestId('field.testForm.capacity2.writtenBy'), findsOneWidget);
    expect(find.text('edited in another place'), findsOneWidget);
    expect(byTestId('field.testForm.capacity.writtenBy'), findsNothing);
  });
}
