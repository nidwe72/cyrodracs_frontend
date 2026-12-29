import 'package:cyrodracs_frontend/core/display.dart';
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/display/alert_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fields/field_test_support.dart';
import 'display_test_support.dart';

/// The Alert (widgetLibrary.md WG8.1): the tone's box, icon, title and text.
void main() {
  testWidgets('value in: title, text and icon in the tone\'s colours; parts named', (tester) async {
    for (final t in DisplayTone.values) {
      await pumpField(tester,
          AlertWidget(model: ValueModel<Object?>('Sold out.'), tone: t, label: label('Note'), testIdBase: 'field.f.e'));
      expect(boxColor(tester, partOf('display')), fillOf(t), reason: '$t');
      expect(find.descendant(of: partOf('value'), matching: find.text('Sold out.')), findsOneWidget);
      expect(textColor(tester, 'Sold out.'), onOf(t), reason: '$t');
      expect(textColor(tester, 'Note'), onOf(t));
      expect(tester.widget<Icon>(find.byIcon(AlertWidget.iconOf(t))).color, onOf(t));
    }
  });

  testWidgets('no text: no alert; it shows when the value arrives', (tester) async {
    final model = ValueModel<Object?>(null);
    await pumpField(tester, AlertWidget(model: model, label: label('Note'), testIdBase: 'field.f.e'));
    expect(partOf('display'), findsNothing);
    expect(find.text('Note'), findsNothing);
    model.value = 'Now there is one.';
    await tester.pump();
    expect(find.text('Now there is one.'), findsOneWidget);
  });

  testWidgets('a renderer draws the value', (tester) async {
    await pumpField(tester,
        AlertWidget(model: ValueModel<Object?>({'name': 'F3', 'year': 1980}), renderer: (v) {
          final r = v as Map;
          return '${r['name']} · ${r['year']}';
        }));
    expect(find.text('F3 · 1980'), findsOneWidget);
  });

  testWidgets('message, loading, nothing to edit', (tester) async {
    await checkStates(tester, AlertWidget(model: ValueModel<Object?>('x'), label: label('Note')));
    await pumpLoading(tester, AlertWidget(model: ValueModel<Object?>('x'), loading: true));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('x'), findsNothing);
  });
}
