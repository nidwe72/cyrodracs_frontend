import 'package:cyrodracs_frontend/core/text.dart' as core;
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/searchable_select_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/finders.dart';
import 'field_test_support.dart';

void main() {
  final field = find.byType(SearchableSelectField);
  final items = [for (var i = 1; i <= 5; i++) {'id': i, 'label': 'Camera $i'}];
  final terms = <String>[];
  Future<({List<Map<String, dynamic>> items, int totalCount})> fetch(String term) async {
    terms.add(term);
    final m = items.where((c) => (c['label'] as String).toLowerCase().contains(term.toLowerCase())).toList();
    return (items: m, totalCount: m.length);
  }

  Widget select(ValueModel<Map<String, dynamic>?> model) =>
      SearchableSelectField(model: model, label: label('Camera'), fetchPage: fetch, testIdBase: 'base');

  setUp(terms.clear);

  testWidgets('value in: the label of the value', (tester) async {
    await pumpField(tester, select(ValueModel({'id': 2, 'label': 'Camera 2'})));
    expect(fieldText(tester, byTestId('base.search')), 'Camera 2');
  });

  testWidgets('value out: a match picked from the list; the search goes to fetchPage', (tester) async {
    final model = ValueModel<Map<String, dynamic>?>(null);
    await pumpField(tester, select(model));
    await tester.tap(find.widgetWithText(TextField, 'Camera'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Camera'), '3');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(terms.last, '3');
    await tester.tap(find.descendant(of: byTestId('base.option'), matching: find.text('Camera 3')));
    await tester.pumpAndSettle();
    expect(model.value?['id'], 3);
  });

  testWidgets('focus: Tab moves into the search', (tester) async {
    await pumpField(tester, select(ValueModel(null)));
    await tabInto(tester);
    expect(focusInside(tester, field), isTrue);
    await tester.pumpAndSettle();
  });

  testWidgets('read-only: the label as a locked value, no search', (tester) async {
    await pumpField(tester, select(ValueModel({'id': 2, 'label': 'Camera 2'}, readOnly: true)));
    expect(find.descendant(of: byTestId('base.value'), matching: find.text('Camera 2')), findsOneWidget);
    expect(byTestId('base.search'), findsNothing);
  });

  testWidgets('message: shown', (tester) async {
    await pumpField(tester, select(ValueModel(null, message: const core.Text.literal('Pick a camera.'))));
    expect(find.text('Pick a camera.'), findsOneWidget);
  });
}
