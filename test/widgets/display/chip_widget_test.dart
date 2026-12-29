import 'package:cyrodracs_frontend/core/display.dart';
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/display/chip_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fields/field_test_support.dart';
import '../../support/finders.dart';
import 'display_test_support.dart';

/// Chips (widgetLibrary.md WG8.1): one outlined chip per item.
void main() {
  testWidgets('a list value: one chip per item, outlined in the tone\'s colour', (tester) async {
    for (final t in DisplayTone.values) {
      await pumpField(tester,
          ChipWidget(model: ValueModel<Object?>(['Nikon', 'Leica']), tone: t, label: label('Brands'), testIdBase: 'field.f.e'));
      expect(find.text('Brands'), findsOneWidget);
      expect(find.descendant(of: byTestId('field.f.e.chip.0'), matching: find.text('Nikon')), findsOneWidget);
      expect(find.descendant(of: byTestId('field.f.e.chip.1'), matching: find.text('Leica')), findsOneWidget);
      final box = tester.widget<Container>(
          find.descendant(of: byTestId('field.f.e.chip.0'), matching: find.byType(Container)).first);
      final shape = (box.decoration! as ShapeDecoration).shape as StadiumBorder;
      expect(shape.side.color, fillOf(t), reason: '$t');
      expect(textColor(tester, 'Nikon'), Color(tokens.colors.text));
    }
  });

  testWidgets('a single value is one chip; empty items are left out; the renderer draws each', (tester) async {
    final model = ValueModel<Object?>('Canon');
    await pumpField(tester, ChipWidget(model: model, testIdBase: 'field.f.e'));
    expect(byTestId('field.f.e.chip.0'), findsOneWidget);
    expect(byTestId('field.f.e.chip.1'), findsNothing);
    model.value = ['', null, 'Zeiss'];
    await tester.pump();
    expect(find.descendant(of: byTestId('field.f.e.chip.0'), matching: find.text('Zeiss')), findsOneWidget);
    await pumpField(tester,
        ChipWidget(model: ValueModel<Object?>([{'code': 'a'}, {'code': 'b'}]), renderer: (v) => '#${(v as Map)['code']}'));
    expect(find.text('#a'), findsOneWidget);
    expect(find.text('#b'), findsOneWidget);
  });

  testWidgets('message, nothing to edit', (tester) async {
    await checkStates(tester, ChipWidget(model: ValueModel<Object?>(['x']), label: label('Brands')));
  });
}
