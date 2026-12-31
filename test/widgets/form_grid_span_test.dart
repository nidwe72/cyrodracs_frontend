import 'dart:convert';
import 'dart:io';

import 'package:cyrodracs_frontend/basic/form_renderer_view.dart';
import 'package:cyrodracs_frontend/core/configured_forms.dart';
import 'package:cyrodracs_frontend/core/grid_placement.dart';
import 'package:cyrodracs_frontend/core/models/app_config_node.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/finders.dart';

/// Spans and weights of a GridLayout in the form view (formDesigner.md DS4.6,
/// DS3.11; phase D3b): the server's placement (`renderer/GridLayout.java`)
/// in [placeGrid], the column weights as flex factors. eventForm's Box
/// `when_grid` (2 columns: year, date, start, end) of the demo fixture.
void main() {
  test('placeGrid: row by row, a span that does not fit starts a new row, capped at the columns', () {
    String rows(List<int> spans, int columns) =>
        gridRows(placeGrid(spans, columns)).map((r) => r.map((c) => '${c.index}@${c.column}x${c.span}').join(' ')).join(' | ');
    expect(rows([1, 1, 1, 1], 2), '0@0x1 1@1x1 | 2@0x1 3@1x1');
    expect(rows([2, 1, 1, 1], 2), '0@0x2 | 1@0x1 2@1x1 | 3@0x1');
    expect(rows([1, 2, 1], 2), '0@0x1 | 1@0x2 | 2@0x1', reason: 'a span 2 after one cell starts a new row');
    expect(rows([5, 1], 3), '0@0x3 | 1@0x1', reason: 'capped at the columns');
    expect(columnWeightsOf([2, 1], 2), [2, 1]);
    expect(columnWeightsOf([2, 1], 3), [1, 1, 1], reason: 'one weight per column, else equal');
  });

  final config = (jsonDecode(File('test/fixtures/demo_forms.json').readAsStringSync()) as Map<String, dynamic>)['appConfig']
      as Map<String, dynamic>;

  /// The fixture with `year`'s hints and `when_grid`'s layout changed.
  ConfiguredForms forms({int? yearSpan, List<int>? weights}) {
    final c = jsonDecode(jsonEncode(config)) as Map<String, dynamic>;
    final f = (c['dataForms'] as List).firstWhere((f) => f['code'] == 'eventForm');
    void walk(Object? n) {
      if (n is Map) {
        if (yearSpan != null && n['code'] == 'year' && n['kind'] == 'DataFormElement') {
          n['hints'] = {'kind': 'LayoutHints', 'code': 'year_hints', 'columnSpan': yearSpan};
        }
        if (weights != null && n['code'] == 'when_grid') (n['layout'] as Map)['columnWeights'] = weights;
        n.values.forEach(walk);
      } else if (n is List) {
        n.forEach(walk);
      }
    }
    walk(f['tree']);
    return ConfiguredForms(AppConfigNode.fromJson(c));
  }

  Future<void> show(WidgetTester tester, ConfiguredForms forms) async {
    installFakeGraphQl((_, __) => null);
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: FormRendererView(form: forms.form('eventForm')!))));
    await tester.pumpAndSettle();
  }

  double width(WidgetTester tester, String key) => tester.getSize(byTestId('field.eventForm.$key')).width;
  double top(WidgetTester tester, String key) => tester.getTopLeft(byTestId('field.eventForm.$key')).dy;

  testWidgets('year with span 2 stands alone in its row; date and start share the next', (tester) async {
    await show(tester, forms(yearSpan: 2));
    expect(width(tester, 'year'), greaterThan(width(tester, 'date') * 1.8));
    expect(top(tester, 'date'), top(tester, 'start'));
    expect(top(tester, 'date'), greaterThan(top(tester, 'year')));
    expect(top(tester, 'end'), greaterThan(top(tester, 'date')));
  });

  testWidgets('column weights 2 : 1 make the first column twice as wide', (tester) async {
    await show(tester, forms(weights: [2, 1]));
    final ratio = width(tester, 'year') / width(tester, 'date');
    expect(ratio, closeTo(2, 0.15));
  });
}
