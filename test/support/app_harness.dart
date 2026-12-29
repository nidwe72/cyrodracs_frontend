import 'package:cyrodracs_frontend/app/app_view.dart';
import 'package:cyrodracs_frontend/app_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/events_app.dart';
import 'fake_graphql.dart';
import 'form_trees.dart';
import 'finders.dart';

/// The AppView harness (widgetLibrary.md WG7, phase WB4a-0): the whole
/// screen of an app (menu, list, editor stack) on the fake GraphQL link,
/// with a small configuration (test/fixtures/events_app.dart). Per WG7
/// only this support code may change when the renderer is restructured;
/// the test bodies on it stay as they are.
///
/// [AppBackend] answers every operation the screens send, from in-memory
/// records; tests change its fields or [AppBackend.evaluate] to steer it
/// and read [FakeLink.calls] to see what was asked.
class AppBackend {
  Map<String, dynamic> appConfig;

  /// Stored records by form code and id (LoadFormData; the list shows
  /// those of eventForm).
  final Map<String, Map<int, Map<String, dynamic>>> records;

  /// Rows of the form tables (GridData), by `<form>.<element>`.
  final Map<String, List<Map<String, dynamic>>> gridRows;

  /// The entity's defaults of a new record (LoadFormDefaults), by form.
  final Map<String, Map<String, dynamic>> defaults;

  /// Options of plain selects, by provider: like the server, the first
  /// evaluation of a form gives every editable entity select its options
  /// (since WB2 there is no by-name EntityOptions call, widgetLibrary.md
  /// WG5.4); [evaluate]'s own options win.
  final Map<String, List<Map<String, dynamic>>> options;

  /// Element states of an evaluation, from its input; by default the
  /// venue options of the series in the form state (the filtered select).
  /// The plain selects' options are added to the first evaluation
  /// ([options]).
  Map<String, Map<String, dynamic>> Function(Map<String, dynamic> input) evaluate;

  /// Messages of a check, by element code; by default none.
  Map<String, String> Function(Map<String, dynamic> input) check = (_) => const {};

  /// The inputs of every SaveFormData, in order.
  final List<Map<String, dynamic>> saves = [];
  int _nextId = 500;

  AppBackend({
    Map<String, dynamic>? appConfig,
    Map<String, Map<int, Map<String, dynamic>>>? records,
    Map<String, List<Map<String, dynamic>>>? gridRows,
    Map<String, Map<String, dynamic>>? defaults,
    Map<String, List<Map<String, dynamic>>>? options,
    Map<String, Map<String, dynamic>> Function(Map<String, dynamic> input)? evaluate,
  })  : appConfig = appConfig ?? eventsAppConfig(),
        records = records ?? {'eventForm': seedEvents()},
        gridRows = gridRows ?? {},
        defaults = defaults ?? {},
        options = options ?? seedOptions,
        evaluate = evaluate ?? filteredVenues;

  /// The default evaluation of eventForm: venue gets the venues of the
  /// series in the form state (none without a series); other forms get no
  /// element states.
  static Map<String, Map<String, dynamic>> filteredVenues(Map<String, dynamic> input) {
    if (input['dataFormCode'] != 'eventForm') return const {};
    final state = {
      for (final e in (input['formState'] as List? ?? const []))
        (e as Map)['key'] as String: e['value'] as String,
    };
    return {
      'venue': {'visible': true, 'options': venuesOfSeries[state['series']] ?? const []},
    };
  }

  /// The server's rule for the first evaluation (changedElement null):
  /// every editable entity select of the form that is not locked gets
  /// its options, unless [states] already has them.
  Map<String, Map<String, dynamic>> _withPlainOptions(
      Map<String, dynamic> input, Map<String, Map<String, dynamic>> states) {
    if (input['changedElement'] != null) return states;
    final result = {...states};
    final locked = [...?(input['lockedElements'] as List?)];
    final form = (appConfig['dataForms'] as List)
        .cast<Map<String, dynamic>>()
        .where((f) => f['code'] == input['dataFormCode'])
        .firstOrNull;
    for (final e in (form?['elements'] as List? ?? const []).cast<Map<String, dynamic>>()) {
      final provider = e['entityProviderRef'] as String?;
      if (e['type'] != 'ENTITY_SELECT' || provider == null || e['editable'] != true) continue;
      if (locked.contains(e['code']) || (result[e['code']]?.containsKey('options') ?? false)) continue;
      result[e['code'] as String] = {'visible': true, ...?result[e['code']], 'options': options[provider] ?? const []};
    }
    return result;
  }

  Map<String, dynamic>? call(String op, Map<String, dynamic> vars) {
    switch (op) {
      // AppConfigService.fetchTree sends an unnamed query; the fake link
      // names it after its fragment
      case 'AppConfigFields':
      case '':
        return {'appConfig': withFormTrees(appConfig)};
      case 'ColumnFilterMetadata':
        return {'columnFilterMetadata': <dynamic>[]};
      case 'ViewData':
        final rows = [
          for (final e in (records['eventForm'] ?? const <int, Map<String, dynamic>>{}).entries)
            {'id': e.key, ...e.value},
        ];
        return {
          'viewData': {'items': rows, 'totalCount': rows.length, 'page': 0, 'pageSize': 10, 'totalPages': 1}
        };
      case 'LoadFormData':
        final values = records[vars['dataFormCode']]?[vars['entityId']];
        return {
          'dataFormData': {'values': values == null ? null : Map<String, dynamic>.of(values)}
        };
      case 'LoadFormDefaults':
        return {
          'dataFormDefaults': {'values': Map<String, dynamic>.of(defaults[vars['dataFormCode']] ?? const {})}
        };
      case 'Evaluate':
        final input = Map<String, dynamic>.from(vars['input'] as Map);
        return {
          'evaluateDataForm': {
            'elements': [
              for (final e in _withPlainOptions(input, evaluate(input)).entries) {'key': e.key, 'value': e.value},
            ]
          }
        };
      case 'CheckDataForm':
        final input = Map<String, dynamic>.from(vars['input'] as Map);
        return {
          'checkDataForm': [
            for (final m in check(input).entries) {'element': m.key, 'message': m.value},
          ]
        };
      case 'GridData':
        final input = vars['input'] as Map;
        final rows = gridRows['${input['dataFormCode']}.${input['elementCode']}'] ?? const [];
        return {
          'gridData': {'items': rows, 'totalCount': rows.length, 'baselineTotal': rows.length}
        };
      case 'SaveFormData':
        final input = Map<String, dynamic>.from(vars['input'] as Map);
        saves.add(input);
        final form = input['dataFormCode'] as String;
        final id = (input['entityId'] as int?) ?? _nextId++;
        final stored = records.putIfAbsent(form, () => {});
        stored[id] = {...?stored[id], ...Map<String, dynamic>.from(input['values'] as Map)};
        return {
          'saveDataFormData': {
            'success': true,
            'error': null,
            'data': {'entityId': id}
          }
        };
      default:
        return null;
    }
  }
}

/// Pumps the app screen ([AppView]) on [backend], with the application's
/// [pages] below the configured views; returns the link.
Future<FakeLink> pumpApp(WidgetTester tester, AppBackend backend, {List<AppPage> pages = const []}) async {
  final link = installFakeGraphQl(backend.call);
  tester.view.physicalSize = const Size(1600, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: AppView(pages: pages))));
  await tester.pumpAndSettle();
  return link;
}

/// Opens a menu entry (a double tap on `menu.<code>`) and waits.
Future<void> openMenu(WidgetTester tester, String code) async {
  final node = byTestId('menu.$code');
  await tester.tap(node);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tap(node);
  await tester.pumpAndSettle();
}

/// Taps the widget with test ID [id] and waits.
Future<void> tapId(WidgetTester tester, String id) async {
  await tester.tap(byTestId(id));
  await tester.pumpAndSettle();
}

/// Types [text] into the text box of element [element] of form [form].
Future<void> typeInto(WidgetTester tester, String form, String element, String text) async {
  await tester.enterText(
      find.descendant(of: byTestId('field.$form.$element'), matching: find.byType(EditableText)), text);
  await tester.pumpAndSettle();
}

/// The open editor path, top to bottom: the texts of `path.0`, `path.1`, …
List<String> editorPath(WidgetTester tester) {
  final texts = <String>[];
  for (var i = 0;; i++) {
    final node = byTestId('path.$i');
    if (node.evaluate().isEmpty) return texts;
    texts.add(tester.widget<Text>(find.descendant(of: node, matching: find.byType(Text))).data!);
  }
}

/// The code of the form on screen (test ID `form.<code>`), or null.
String? openForm(WidgetTester tester) {
  final ids = find
      .byWidgetPredicate((w) =>
          w is Semantics &&
          (w.properties.identifier?.startsWith('form.') ?? false) &&
          w.properties.identifier!.split('.').length == 2)
      .evaluate()
      .map((e) => (e.widget as Semantics).properties.identifier!)
      .toList();
  return ids.isEmpty ? null : ids.single.substring('form.'.length);
}

/// The names of the operations sent since call number [from].
List<String> opsSince(FakeLink link, int from) =>
    link.calls.skip(from).map((c) => c.operationName).toList();

/// The texts of the items of the drop-down of select [element].
List<String> selectItems(WidgetTester tester, String form, String element) => tester
    .widget<DropdownButton<int>>(
        find.descendant(of: byTestId('field.$form.$element'), matching: find.byType(DropdownButton<int>)))
    .items!
    .map((i) => (i.child as Text).data!)
    .toList();

/// Chooses [text] in the drop-down of select [element] of form [form].
Future<void> choose(WidgetTester tester, String form, String element, String text) async {
  await tester.tap(
      find.descendant(of: byTestId('field.$form.$element'), matching: find.byType(DropdownButton<int>)));
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

/// The text in the text box of element [element] of form [form].
String fieldText(WidgetTester tester, String form, String element) => tester
    .widget<EditableText>(
        find.descendant(of: byTestId('field.$form.$element'), matching: find.byType(EditableText)))
    .controller
    .text;

/// Whether the "Unsaved changes" dialog is open.
bool unsavedDialogShown() => find.text('Unsaved changes').evaluate().isNotEmpty;
