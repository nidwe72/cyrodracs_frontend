import 'package:cyrodracs_frontend/core/text.dart' as core;
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/slider_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'field_test_support.dart';

void main() {
  final field = find.byType(SliderField);
  double sliderValue(WidgetTester tester) => tester.widget<Slider>(find.byType(Slider)).value;

  testWidgets('value in: in the label', (tester) async {
    await pumpField(tester, SliderField(model: ValueModel<double?>(30), label: label('Zoom'), min: 0, max: 100));
    expect(find.text('Zoom: 30'), findsOneWidget);
  });

  testWidgets('value in: empty shows the minimum', (tester) async {
    await pumpField(tester, SliderField(model: ValueModel<double?>(null), label: label('Zoom'), min: 10, max: 100));
    expect(sliderValue(tester), 10);
  });

  testWidgets('value out: dragging writes, letting go is reported', (tester) async {
    final model = ValueModel<double?>(0);
    double? end;
    await pumpField(tester,
        SliderField(model: model, label: label('Zoom'), min: 0, max: 100, onChangeEnd: (v) => end = v));
    await tester.drag(find.byType(Slider), const Offset(200, 0));
    await tester.pump();
    expect(model.value, greaterThan(0));
    expect(end, model.value);
  });

  testWidgets('focus: Tab moves into the field', (tester) async {
    await pumpField(tester, SliderField(model: ValueModel<double?>(0), label: label('Zoom'), min: 0, max: 100));
    await tabInto(tester);
    expect(focusInside(tester, field), isTrue);
  });

  testWidgets('read-only: disabled', (tester) async {
    await pumpField(tester,
        SliderField(model: ValueModel<double?>(5, readOnly: true), label: label('Zoom'), min: 0, max: 100));
    expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);
  });

  testWidgets('message: shown', (tester) async {
    await pumpField(
        tester,
        SliderField(
            model: ValueModel<double?>(5, message: const core.Text.literal('Too low.')),
            label: label('Zoom'),
            min: 0,
            max: 100));
    expect(find.text('Too low.'), findsOneWidget);
  });
}
