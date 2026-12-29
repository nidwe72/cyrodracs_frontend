import 'package:cyrodracs_frontend/core/description.dart';
import 'package:cyrodracs_frontend/core/display.dart';
import 'package:cyrodracs_frontend/widgets/display/badge_widget.dart';
import 'package:cyrodracs_frontend/widgets/fields/locked_value.dart';
import 'package:cyrodracs_frontend/widgets/fields/text_input_field.dart';
import 'package:cyrodracs_frontend/widgets/widget_registry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/finders.dart';
import '../support/form_harness.dart';

/// The widget registry (widgetLibrary.md WG12.2, phase WB8): the
/// framework's built-ins, what an application may register, and how the
/// renderer asks it.
void main() {
  group('the registry', () {
    test('the built-ins: the five display types and the plain renderer', () {
      final r = WidgetRegistry.standard;
      expect(r.elementKinds.toSet(), {'alert', 'badge', 'chip', 'card', 'statusDot'});
      expect(r.rendererNames.toList(), ['plain']);
      expect(r.renderer('plain'), same(plainDisplay));
      expect(r.elementBuilder('inputString'), isNull, reason: 'the renderer draws inputs itself');
    });

    test("an application's entries override and add to the built-ins", () {
      Widget mine(ElementWidgetRequest r) => const SizedBox();
      String upper(Object? v) => '$v'.toUpperCase();
      final r = WidgetRegistry(elements: {'badge': mine, 'inputString': mine}, renderers: {'upper': upper});
      expect(r.elementBuilder('badge'), same(mine));
      expect(r.elementBuilder('inputString'), same(mine));
      expect(r.elementBuilder('alert'), isNotNull, reason: 'built-ins stay');
      expect(r.renderer('upper'), same(upper));
      expect(r.renderer('plain'), same(plainDisplay));
      expect(WidgetRegistry.standard.elementBuilder('inputString'), isNull, reason: 'the standard set is unchanged');
    });

    test('kinds an application may not register yet', () {
      Widget mine(ElementWidgetRequest r) => const SizedBox();
      for (final kind in ['app:rating', 'myWidget', 'INPUT_STRING', 'textWithCompletions', 'grid']) {
        expect(() => WidgetRegistry(elements: {kind: mine}), throwsArgumentError, reason: kind);
      }
    });

    testWidgets('of: the nearest scope, else the standard set', (tester) async {
      final mine = WidgetRegistry(renderers: {'x': (v) => 'x'});
      late WidgetRegistry outside, inside;
      await tester.pumpWidget(Column(children: [
        Builder(builder: (c) {
          outside = WidgetRegistry.of(c);
          return const SizedBox();
        }),
        WidgetRegistryScope(
            registry: mine,
            child: Builder(builder: (c) {
              inside = WidgetRegistry.of(c);
              return const SizedBox();
            })),
      ]));
      expect(outside, same(WidgetRegistry.standard));
      expect(inside, same(mine));
    });
  });

  group('the renderer asks the registry', () {
    testWidgets('a registered element type replaces the built-in widget and writes the record', (tester) async {
      Map<String, dynamic>? values;
      late ElementWidgetRequest got;
      await pumpForm(
        tester,
        [element('name', 'inputString', mandatory: true), element('other', 'inputString', editable: false)],
        initialValues: {'name': 'F3', 'other': 'x'},
        onValuesChanged: (v) => values = v,
        widgets: WidgetRegistry(elements: {
          'inputString': (r) {
            if (r.element.key == 'name') got = r;
            return TextButton(onPressed: () => r.model.value = 'F4', child: Text('mine ${r.model.value}'));
          },
        }),
      );
      expect(find.byType(TextInputField), findsNothing);
      expect(find.text('mine F3'), findsOneWidget);
      expect(got.formCode, 'testForm');
      expect(got.testIdBase, 'field.testForm.name');
      expect(got.label.resolve(), 'name *', reason: 'mandatory as the field widgets show it');
      expect(find.byType(LockedValue), findsOneWidget, reason: 'a locked element stays as the renderer draws it');
      await tester.tap(find.text('mine F3'));
      await tester.pumpAndSettle();
      expect(values?['name'], 'F4');
      expect(find.text('mine F4'), findsOneWidget);
    });

    testWidgets('a display element with a registered renderer name uses it; without one the plain renderer',
        (tester) async {
      await pumpForm(
        tester,
        [element('kind', 'BADGE'), element('kind2', 'BADGE')],
        initialValues: {'kind': 'person', 'kind2': 'person'},
        widgets: WidgetRegistry(renderers: {'upper': (v) => '$v'.toUpperCase()}),
        describe: (d) => FormDescription.fromJson({
          ...d.toJson(),
          'v': 1,
          'elements': [
            for (final e in d.elements) {...e.toJson(), if (e.key == 'kind') 'renderer': 'upper'},
          ],
        }),
      );
      expect(find.byType(BadgeWidget), findsNWidgets(2));
      expect(find.descendant(of: byTestId('field.testForm.kind.value'), matching: find.text('PERSON')), findsOneWidget);
      expect(find.descendant(of: byTestId('field.testForm.kind2.value'), matching: find.text('person')), findsOneWidget);
    });

    testWidgets('an unknown element type keeps its placeholder', (tester) async {
      await pumpForm(tester, [element('x', 'SPACESHIP')], widgets: WidgetRegistry());
      expect(byTestId('field.testForm.x.unknownType'), findsOneWidget);
    });
  });
}
