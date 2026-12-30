// Tabs, width classes and fill window in a form (renderables.md RN2.8, RN4,
// RN15.16 "3-9 built"; parley P11 A, P12 A, P17 A, P22 A, P134 A; phase
// 3-9): the tab row opens the first drawn tab, a tab whose pieces are all
// hidden is not drawn, on a compact container the row is a dropdown, a
// blocked Save opens the tab that holds the error and marks it; an HBox
// stacks below 600 px of its container unless it keeps its children in one
// line; a form that fills the window keeps its buttons at the bottom and
// shares the height between its tables by their stretch hints.
import 'package:cyrodracs_frontend/basic/fill_column.dart';
import 'package:cyrodracs_frontend/basic/form_renderer_view.dart';
import 'package:cyrodracs_frontend/core/description.dart';
import 'package:cyrodracs_frontend/models/data_form_element.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/finders.dart';

ElementDescription _input(String key, {bool mandatory = false}) =>
    ElementDescription(key: key, label: key, type: DataFormElementType.inputString, editable: true, mandatory: mandatory);

FormDescription _tabsForm() {
  final first = _input('firstName');
  final last = _input('lastName', mandatory: true);
  final street = _input('street');
  final secret = _input('secret');
  PieceDescription tab(String key, String label, List<FormNodeDescription> nodes) =>
      PieceDescription(kind: 'Tab', key: key, label: label, holdsFields: true, children: nodes);
  final tabs = PieceDescription(kind: 'Tabs', key: 'f_tabs', holdsFields: true, children: [
    tab('tabDetails', 'Details', [first]),
    tab('tabMore', 'More', [last, street]),
    tab('tabHidden', 'Hidden', [secret]),
  ]);
  return FormDescription.tree('f',
      content: FormContentDescription(code: 'f_content', children: [first, last, street, secret], nodes: [tabs]));
}

FormDescription _rowForm({bool keepInOneLine = false}) {
  final a = _input('a');
  final b = _input('b');
  final box = PieceDescription(
      kind: 'Box',
      key: 'row',
      holdsFields: true,
      layout: PieceLayoutDescription('HBoxLayout', keepInOneLine: keepInOneLine),
      children: [a, b]);
  return FormDescription.tree('f', content: FormContentDescription(code: 'f_content', children: [a, b], nodes: [box]));
}

void main() {
  void install() => installFakeGraphQl((op, vars) {
        if (op != 'Evaluate') return null;
        return {
          'evaluateDataForm': {
            'elements': [
              {'key': 'secret', 'value': {'visible': false}},
            ],
          },
        };
      });

  Future<void> pump(WidgetTester tester, FormDescription form, {double width = 1200, bool scroll = true}) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final view = FormRendererView(form: form, entityId: 1, initialValues: const {});
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: scroll ? SingleChildScrollView(child: view) : view)));
    await tester.pumpAndSettle();
  }

  testWidgets('the first drawn tab opens; another opens by its tab; a tab with only hidden pieces is not drawn',
      (tester) async {
    install();
    await pump(tester, _tabsForm());
    expect(byTestId('form.f.tabs.f_tabs'), findsOneWidget);
    expect(byTestId('form.f.tab.tabDetails'), findsOneWidget);
    expect(byTestId('form.f.tab.tabMore'), findsOneWidget);
    expect(byTestId('form.f.tab.tabHidden'), findsNothing, reason: 'its only field is hidden');
    expect(byTestId('field.f.firstName'), findsOneWidget);
    expect(byTestId('field.f.street'), findsNothing, reason: 'the other tab is offstage');
    await tester.tap(byTestId('form.f.tab.tabMore'));
    await tester.pumpAndSettle();
    expect(byTestId('field.f.street'), findsOneWidget);
    expect(byTestId('form.f.tab.tabMore.content'), findsOneWidget);
    expect(byTestId('field.f.firstName'), findsNothing);
  });

  testWidgets('a blocked Save opens the tab that holds the error and marks it', (tester) async {
    install();
    await pump(tester, _tabsForm());
    expect(byTestId('form.f.tab.tabMore.error'), findsNothing);
    await tester.tap(byTestId('form.f.save'));
    await tester.pumpAndSettle();
    expect(byTestId('form.f.tab.tabMore.error'), findsOneWidget);
    expect(byTestId('form.f.tab.tabDetails.error'), findsNothing);
    expect(byTestId('field.f.lastName'), findsOneWidget, reason: 'the tab with the error is open');
  });

  testWidgets('on a compact container the tab row is a dropdown', (tester) async {
    install();
    await pump(tester, _tabsForm(), width: 390);
    final tabs = byTestId('form.f.tabs.f_tabs');
    expect(tabs, findsOneWidget);
    expect(find.descendant(of: tabs, matching: find.byType(DropdownButton<String>)), findsOneWidget);
    await tester.tap(tabs);
    await tester.pumpAndSettle();
    await tester.tap(byTestId('form.f.tab.tabMore').last);
    await tester.pumpAndSettle();
    expect(byTestId('field.f.street'), findsOneWidget);
  });

  testWidgets('an HBox puts its fields side by side when wide and stacks them when compact', (tester) async {
    install();
    await pump(tester, _rowForm());
    expect(tester.getTopLeft(byTestId('field.f.a')).dy, tester.getTopLeft(byTestId('field.f.b')).dy);
    await pump(tester, _rowForm(), width: 400);
    expect(tester.getTopLeft(byTestId('field.f.b')).dy, greaterThan(tester.getTopLeft(byTestId('field.f.a')).dy));
    await pump(tester, _rowForm(keepInOneLine: true), width: 400);
    expect(tester.getTopLeft(byTestId('field.f.a')).dy, tester.getTopLeft(byTestId('field.f.b')).dy,
        reason: 'keep in one line');
  });

  testWidgets('a form that fills the window keeps its buttons at the bottom', (tester) async {
    install();
    final form = _rowForm();
    final filling = FormDescription.tree('f', content: form.content, height: FormDescription.fillWindow);
    await pump(tester, filling, scroll: false);
    // the window is 900 high, the padding 24: Save ends at the bottom of the form
    expect(tester.getBottomLeft(byTestId('form.f.save')).dy, greaterThan(800));
    await pump(tester, form, scroll: false);
    expect(tester.getBottomLeft(byTestId('form.f.save')).dy, lessThan(400), reason: 'scroll: as high as its content');
  });

  testWidgets('in a form that fills the window its tables share the height by their stretch hints', (tester) async {
    install();
    ElementDescription table(String key, int stretch) => ElementDescription(
        key: key,
        label: key,
        type: DataFormElementType.grid,
        editable: true,
        stretch: stretch,
        tableColumns: const [GridTableColumn(key: 'name', header: 'Name')]);
    final staff = table('staff', 2);
    final members = table('members', 1);
    final form = FormDescription.tree('f',
        content: FormContentDescription(code: 'f_content', children: [staff, members]),
        height: FormDescription.fillWindow);
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: FormRendererView(form: form, entityId: null, initialValues: const {}))));
    await tester.pumpAndSettle();
    final a = tester.getSize(byTestId('field.f.staff')).height;
    final b = tester.getSize(byTestId('field.f.members')).height;
    expect(a / b, closeTo(2, 0.05));
    expect(tester.getSize(byTestId('field.f.staff')).width, greaterThan(1000), reason: 'the full width');
  });

  testWidgets('a FillColumn shares the free height by flex, keeps minimum heights and grows instead of squeezing',
      (tester) async {
    Future<List<double>> heights(double least) async {
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 300,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: least),
              child: const FillColumn(children: [
                SizedBox(key: ValueKey('fixed'), height: 100),
                FillSlot(flex: 2, minHeight: 50, child: SizedBox.expand(key: ValueKey('staff'))),
                FillSlot(flex: 1, minHeight: 50, child: SizedBox.expand(key: ValueKey('members'))),
              ]),
            ),
          ),
        ),
      ));
      return [
        for (final k in ['fixed', 'staff', 'members']) tester.getSize(find.byKey(ValueKey(k))).height,
      ];
    }

    expect(await heights(400), [100, 200, 100], reason: '2 : 1 of the 300 left');
    expect(await heights(150), [100, 50, 50], reason: 'the minimum heights: the column grows to 200');
    expect(tester.getSize(find.byType(FillColumn)).height, 200);
  });
}
