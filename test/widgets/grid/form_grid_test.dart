// The form grid on list models (widgetLibrary.md WG4.1, WG5.1): stored rows
// from a fake data source, pending rows (gridElement.md G7.8) from a
// pending list model, remove, all rows without a page, sort, delete with
// its confirmation.
import 'package:cyrodracs_frontend/core/form_data_source.dart';
import 'package:cyrodracs_frontend/core/list_model.dart';
import 'package:cyrodracs_frontend/core/models/column_filter_meta.dart';
import 'package:cyrodracs_frontend/core/models/data_form_element.dart';
import 'package:cyrodracs_frontend/core/models/editor_stack.dart';
import 'package:cyrodracs_frontend/core/record_model.dart';
import 'package:cyrodracs_frontend/widgets/grid/form_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/fake_form_data_source.dart';
import '../../support/finders.dart';

const columns = [
  GridTableColumn(key: 'comment', header: 'Comment'),
  GridTableColumn(key: 'paid', header: 'Paid'),
];

PendingChild pendingRow(String comment, {String table = 'registrations'}) => PendingChild(
      dataFormCode: 'registrationForm',
      values: {'comment': comment, 'paid': 'false'},
      sourceElementCode: table,
    );

Future<void> pumpGrid(
  WidgetTester tester, {
  required FakeFormDataSource data,
  int? entityId,
  ListModel<RecordModel>? pending,
  ListModel<Map<String, Object?>>? rows,
  void Function(int index)? onRemovePending,
  Future<String?> Function(int id)? onDeleteAction,
  Map<String, dynamic> values = const {},
}) async {
  tester.view.physicalSize = const Size(1400, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: FormGrid(
          label: 'Registrations',
          dataFormCode: 'eventForm',
          elementCode: 'registrations',
          entityId: entityId,
          dataSource: data,
          values: values,
          tableColumns: columns,
          pending: pending ?? ListModel<RecordModel>(),
          onRemovePending: onRemovePending,
          onDeleteAction: onDeleteAction,
          rows: rows,
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  final stored = <Map<String, Object?>>[
    {'id': 1, 'comment': 'early', 'paid': 'true'},
    {'id': 2, 'comment': 'late', 'paid': 'false'},
  ];

  testWidgets('stored rows come from the data source into the list model', (tester) async {
    final data = FakeFormDataSource(gridRows: {'registrations': stored});
    final rows = ListModel<Map<String, Object?>>();
    await pumpGrid(tester, data: data, entityId: 7, rows: rows, values: {'name': 'Fair', 'none': null});

    expect(data.rowsCalls, hasLength(1));
    final call = data.rowsCalls.single;
    expect(call.elementKey, 'registrations');
    expect(call.entityId, 7);
    expect(call.values, {'name': 'Fair', 'none': null});
    expect(call.sort, isNull);
    expect(call.filter, isNull);
    expect(rows.items, stored);
    expect(byTestId('grid.eventForm.registrations.row.1.comment'), findsOneWidget);
    expect(byTestId('grid.eventForm.registrations.row.2.comment'), findsOneWidget);
    expect(find.text('late'), findsOneWidget);
    expect(find.text('(2)'), findsOneWidget);
  });

  testWidgets('a new record shows its pending rows with the badge, no stored rows', (tester) async {
    final data = FakeFormDataSource(gridRows: {'registrations': stored});
    final pending = ListModel<RecordModel>(items: [
      pendingRow('first'),
      pendingRow('elsewhere', table: 'otherTable'),
      pendingRow('second'),
    ]);
    await pumpGrid(tester, data: data, pending: pending);

    expect(data.rowsCalls, isEmpty, reason: 'a record without id asks for no rows');
    expect(find.text('first'), findsOneWidget);
    expect(find.text('second'), findsOneWidget);
    expect(find.text('elsewhere'), findsNothing, reason: 'only the rows of this table');
    expect(find.text('pending'), findsOneWidget, reason: 'one badge, on the first row');
    expect(byTestId('grid.eventForm.registrations.pending.1.comment'), findsOneWidget);
    expect(find.text('(2)'), findsOneWidget);
  });

  testWidgets('remove names the pending row within the table; the list model drives the grid',
      (tester) async {
    final pending = ListModel<RecordModel>(items: [
      pendingRow('elsewhere', table: 'otherTable'),
      pendingRow('first'),
      pendingRow('second'),
    ]);
    final removed = <int>[];
    await pumpGrid(tester, data: FakeFormDataSource(), pending: pending, onRemovePending: (i) {
      removed.add(i);
      final mine = [
        for (var k = 0; k < pending.length; k++)
          if ((pending[k] as PendingChild).sourceElementCode == 'registrations') k
      ];
      pending.removeAt(mine[i]);
    });

    await tester.tap(find.descendant(
        of: byTestId('grid.eventForm.registrations.pending.1.remove'),
        matching: find.byTooltip('Remove')));
    await tester.pumpAndSettle();
    expect(removed, [1]);
    expect(find.text('second'), findsNothing);
    expect(find.text('first'), findsOneWidget);
    expect(find.text('(1)'), findsOneWidget);

    // A row added to the list model shows up without a rebuild from outside.
    pending.add(pendingRow('third'));
    await tester.pumpAndSettle();
    expect(find.text('third'), findsOneWidget);
    expect(find.text('(2)'), findsOneWidget);
  });

  testWidgets('no page: all rows; the badge counts against all of them (N of M)', (tester) async {
    final many = [
      for (var i = 1; i <= 30; i++) {'id': i, 'comment': 'c$i', 'paid': 'false'}
    ];
    final data = FakeFormDataSource(
      gridRows: {'registrations': many},
      rowFilter: (call, rows) => rows.where((r) => (r['id'] as int).isOdd).toList(),
    );
    final rows = ListModel<Map<String, Object?>>();
    await pumpGrid(tester, data: data, entityId: 7, rows: rows);

    final call = data.rowsCalls.single;
    expect(call.page, 0);
    expect(call.pageSize, isNull, reason: 'gridElement.md G1.6.4: all rows');
    expect(rows.length, 15);
    expect(rows.total, 15);
    expect(find.text('(15 of 30)'), findsOneWidget);
  });

  testWidgets('sort and a column filter go to the data source', (tester) async {
    final data = FakeFormDataSource(
      gridRows: {'registrations': stored},
      gridColumns: {
        'registrations': [
          ColumnFilterMeta.fromJson({'columnKey': 'comment', 'filterType': 'STRING'}),
        ],
      },
    );
    await pumpGrid(tester, data: data, entityId: 7);

    await tester.tap(byTestId('sort.eventForm.registrations.comment'));
    await tester.pumpAndSettle();
    final sort = data.rowsCalls.last.sort!;
    expect([sort.field, sort.ascending], ['comment', true]);

    final filter = find.descendant(
        of: byTestId('filter.eventForm.registrations.comment'), matching: find.byType(TextField));
    await tester.tap(filter);
    await tester.pump();
    await tester.enterText(filter, 'ear');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(data.rowsCalls.last.filter, {
      'type': 'AND_GROUP',
      'children': [
        {'type': 'COMPARISON', 'field': 'comment', 'operator': 'LIKE', 'value': '%ear%'}
      ],
    });
    expect(data.rowsCalls.last.sort!.field, 'comment', reason: 'the sort stays');
  });

  testWidgets('delete asks first; Cancel keeps the row, Delete deletes and fetches again',
      (tester) async {
    final data = FakeFormDataSource(gridRows: {'registrations': stored});
    final deleted = <int>[];
    await pumpGrid(tester, data: data, entityId: 7, onDeleteAction: (id) async {
      deleted.add(id);
      return null;
    });
    Finder deleteOf(int id) => find.descendant(
        of: byTestId('grid.eventForm.registrations.row.$id.delete'), matching: find.byTooltip('Delete'));

    await tester.tap(deleteOf(2));
    await tester.pumpAndSettle();
    expect(find.text('Delete row'), findsOneWidget);
    expect(find.text('This row is deleted from the database now, '
        'even if you leave the form without saving.'), findsOneWidget);
    await tester.tap(find.descendant(of: byTestId('dialog.cancel'), matching: find.text('Cancel')));
    await tester.pumpAndSettle();
    expect(deleted, isEmpty);
    expect(data.rowsCalls, hasLength(1));

    await tester.tap(deleteOf(2));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: byTestId('dialog.confirm'), matching: find.text('Delete')));
    await tester.pumpAndSettle();
    expect(deleted, [2]);
    expect(data.rowsCalls, hasLength(2), reason: 'the rows are fetched again');
  });

  testWidgets('a failed delete shows the error and keeps the rows', (tester) async {
    final data = FakeFormDataSource(gridRows: {'registrations': stored});
    await pumpGrid(tester, data: data, entityId: 7, onDeleteAction: (id) async => 'in use');
    await tester.tap(find.descendant(
        of: byTestId('grid.eventForm.registrations.row.1.delete'), matching: find.byTooltip('Delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: byTestId('dialog.confirm'), matching: find.text('Delete')));
    await tester.pumpAndSettle();
    expect(find.text('Could not delete the row: in use'), findsOneWidget);
    expect(data.rowsCalls, hasLength(1));
  });

  test('ListPage keeps the unfiltered total; ListSort ascending by default', () {
    final page = ListPage(const [], total: 3, unfilteredTotal: 9);
    expect([page.total, page.unfilteredTotal], [3, 9]);
    expect(ListPage(const []).unfilteredTotal, isNull);
    expect(const ListSort('name').ascending, isTrue);
  });
}
