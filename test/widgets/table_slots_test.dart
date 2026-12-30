// A form table's slots (renderables.md RN2.8, RN15.16 "3-8 built"; parley
// P18 A, P32 A, P41 A; phase 3-8): the actions slots the server fills from
// the table's flags decide "+", edit and delete (a description without them
// keeps today's buttons); stored extra Actions are drawn beside the "+" and at
// the row's end; the title, empty and footer slots are drawn from what the
// evaluation filled under their codes; a row whose renderer cell holds an
// Each shown as a table grows (TrinaRow.height).
import 'package:cyrodracs_frontend/basic/form_renderer_view.dart';
import 'package:cyrodracs_frontend/core/description.dart';
import 'package:cyrodracs_frontend/core/rendered.dart';
import 'package:cyrodracs_frontend/models/data_form_element.dart';
import 'package:cyrodracs_frontend/widgets/grid/trina_grid_adapter.dart';
import 'package:cyrodracs_frontend/widgets/grid/trina_grid_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/finders.dart';

Map<String, dynamic> _filled(String code, String text) => {
      'plain': text,
      'filled': {
        'v': 1,
        'kind': 'EntityRenderer',
        'code': code,
        'layout': {'kind': 'HBoxLayout'},
        'children': [
          {'kind': 'Box', 'code': code, 'layout': {'kind': 'HBoxLayout'}, 'children': [text]},
        ],
      },
    };

/// An Each shown as a table with two rows and a header, as the server sends it in a cell.
Map<String, dynamic> nestedTable() => {
      'v': 1,
      'kind': 'EntityRenderer',
      'code': 'contactAddresses',
      'children': [
        {
          'kind': 'Each',
          'code': 'addresses',
          'showAs': 'table',
          'columns': [
            {'code': 'col_street', 'header': 'Street'},
            {'code': 'col_city', 'header': 'City'},
          ],
          'children': [
            for (final (street, city) in [('Sporgasse 3', 'Graz'), ('Hauptplatz 1', 'Linz')])
              {
                'kind': 'tableRow',
                'children': [
                  {'kind': 'tableCell', 'column': 'col_street', 'children': [street]},
                  {'kind': 'tableCell', 'column': 'col_city', 'children': [city]},
                ],
              },
          ],
          'more': '+1 more',
        },
      ],
    };

const _add = ActionDescription(key: 'addresses_add', type: 'ADD', style: 'NORMAL', framework: true);
const _edit = ActionDescription(key: 'addresses_edit', type: 'EDIT', style: 'NORMAL', framework: true);
const _delete = ActionDescription(key: 'addresses_delete', type: 'DELETE', style: 'DESTRUCTIVE', framework: true);

FormDescription _form({
  List<ActionDescription>? actions,
  List<ActionDescription>? rowActions,
  bool slots = false,
}) {
  final table = ElementDescription(
    key: 'addresses',
    label: 'addresses',
    type: DataFormElementType.grid,
    editable: true,
    dataFormRef: 'addressForm',
    rowFormLabel: 'Address',
    parentReference: 'contact',
    tableColumns: const [GridTableColumn(key: 'street', header: 'Street'), GridTableColumn(key: 'lines', header: 'Lines')],
    tableActions: actions,
    tableRowActions: rowActions,
    tableTitle: slots ? const PieceDescription(kind: 'TableTitle', key: 'addresses_title') : null,
    tableEmpty: slots ? const PieceDescription(kind: 'TableEmpty', key: 'addresses_empty') : null,
    tableFooter: slots ? const PieceDescription(kind: 'TableFooter', key: 'addresses_footer') : null,
  );
  return FormDescription.tree('f',
      entityValue: 'CONTACT', content: FormContentDescription(code: 'f_content', children: [table], nodes: [table]));
}

void main() {
  var rows = <Map<String, dynamic>>[];
  final opened = <String>[];
  final deleted = <int>[];

  setUp(() {
    rows = [
      {
        'id': 7,
        'street': 'Sporgasse 3',
        'lines': 'Sporgasse 3 · Graz',
        '@filled': {'lines': nestedTable()},
      },
    ];
    opened.clear();
    deleted.clear();
  });

  void install() => installFakeGraphQl((op, vars) => switch (op) {
        'Evaluate' => {
            'evaluateDataForm': {
              'elements': [
                {'key': 'addresses_title', 'value': {'visible': true, 'filled': _filled('addresses_title', 'Addresses of Karl')}},
                {'key': 'addresses_empty', 'value': {'visible': true, 'filled': _filled('addresses_empty', 'No address yet')}},
                {'key': 'addresses_footer', 'value': {'visible': true, 'filled': _filled('addresses_footer', 'Main address first')}},
              ],
            },
          },
        'ColumnFilterMetadata' => {'columnFilterMetadata': <dynamic>[]},
        'GridData' => {'gridData': {'items': rows, 'totalCount': rows.length, 'baselineTotal': rows.length}},
        _ => null,
      });

  Future<void> pump(WidgetTester tester, FormDescription form) async {
    tester.view.physicalSize = const Size(1400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: FormRendererView(
      form: form,
      entityId: 1,
      initialValues: const {},
      onGridAction: ({required targetDataFormRef, entityId, contextBindings = const {}, childLabel, sourceElementCode,
              parentReference}) =>
          opened.add('$targetDataFormRef:${entityId ?? 'new'}'),
      onGridDelete: ({required dataFormCode, required elementCode, required entityId}) async {
        deleted.add(entityId);
        return null;
      },
    )))));
    await tester.pumpAndSettle();
  }

  testWidgets('without actions slots (before 3-8) the table keeps "+", edit and delete', (tester) async {
    install();
    await pump(tester, _form());
    expect(byTestId('grid.f.addresses.add'), findsOneWidget);
    expect(byTestId('grid.f.addresses.row.7.edit'), findsOneWidget);
    expect(byTestId('grid.f.addresses.row.7.delete'), findsOneWidget);
    expect(find.text('addresses'), findsOneWidget, reason: 'the header shows the code');
    await tester.tap(byTestId('grid.f.addresses.row.7.edit'));
    await tester.pumpAndSettle();
    expect(opened, ['addressForm:7'], reason: 'a grown row takes taps');
  });

  testWidgets('the flags decide: Add on, Edit and Delete off', (tester) async {
    install();
    await pump(tester, _form(actions: const [_add], rowActions: const []));
    expect(byTestId('grid.f.addresses.add'), findsOneWidget);
    expect(byTestId('grid.f.addresses.row.7.edit'), findsNothing);
    expect(byTestId('grid.f.addresses.row.7.delete'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await pump(tester, _form(actions: const [], rowActions: const [_edit, _delete]));
    expect(byTestId('grid.f.addresses.add'), findsNothing);
    expect(byTestId('grid.f.addresses.row.7.edit'), findsOneWidget);
    expect(byTestId('grid.f.addresses.row.7.delete'), findsOneWidget);
  });

  testWidgets('stored extra Actions: a labelled Add in the header, an Edit and a Delete at the row end',
      (tester) async {
    install();
    await pump(
        tester,
        _form(actions: const [
          _add,
          ActionDescription(key: 'addAddress', type: 'ADD', label: 'Add an address'),
        ], rowActions: const [
          ActionDescription(key: 'open', type: 'EDIT', label: 'Open'),
          ActionDescription(key: 'remove', type: 'DELETE', label: 'Remove'),
        ]));
    expect(byTestId('grid.f.addresses.row.7.edit'), findsNothing, reason: 'the framework Edit is off');
    expect(byTestId('grid.f.addresses.row.7.delete'), findsNothing, reason: 'the framework Delete is off');
    await tester.tap(byTestId('grid.f.addresses.row.7.action.open'));
    await tester.pumpAndSettle();
    expect(opened, ['addressForm:7']);
    await tester.tap(byTestId('grid.f.addresses.action.addAddress'));
    await tester.pumpAndSettle();
    expect(opened, ['addressForm:7', 'addressForm:new']);
    await tester.tap(byTestId('grid.f.addresses.row.7.action.remove'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('dialog.confirm'));
    await tester.pumpAndSettle();
    expect(deleted, [7], reason: 'a stored Delete asks like the row delete and deletes through the table');
  });

  testWidgets('title, footer and empty are drawn from the evaluation', (tester) async {
    install();
    await pump(tester, _form(slots: true));
    expect(byTestId('grid.f.addresses.title'), findsOneWidget);
    expect(find.text('Addresses of Karl', findRichText: true), findsOneWidget);
    expect(find.text('addresses'), findsNothing, reason: 'the title replaces the code');
    expect(find.text('Main address first', findRichText: true), findsOneWidget);
    expect(find.text('No address yet', findRichText: true), findsNothing, reason: 'the table has a row');
    rows = [];
    await tester.pumpWidget(const SizedBox());
    await pump(tester, _form(slots: true));
    expect(byTestId('grid.f.addresses.empty'), findsOneWidget);
    expect(find.text('No address yet', findRichText: true), findsOneWidget);
    expect(find.text('No entries.'), findsNothing);
  });

  testWidgets('a row with a nested table grows and draws the table with its header (P41 A)', (tester) async {
    install();
    await pump(tester, _form());
    expect(find.text('City'), findsOneWidget, reason: 'the nested header');
    expect(find.text('Linz', findRichText: true), findsOneWidget);
    expect(find.text('+1 more'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('the row height counts the nested table\'s lines; other rows keep 44 px', () {
    expect(nestedTableLines(nestedTable()), 4, reason: 'header, two rows, the more words');
    expect(rowHeightFor({'@filled': {'lines': nestedTable()}}), 4 * kNestedTableLine + kNestedTableRowPadding);
    expect(rowHeightFor({'id': 1, 'street': 'x'}), isNull);
    expect(rowHeightFor({'@filled': {'tags': {'kind': 'EntityRenderer', 'children': <dynamic>[]}}}), isNull);
    expect(computeGridBodyHeight(rowCount: 2, headerHeight: 40, rowHeights: const [null, 100]),
        computeGridBodyHeight(rowCount: 2, headerHeight: 40) + 100 - kTrinaRowHeight);
  });
}
