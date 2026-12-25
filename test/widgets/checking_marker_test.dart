// The form's "checking" marker (widgetLibrary.md WG10.5, testing.md T4.2,
// phase WB5a): one semantics node without a label whose test ID is
// `form.<form>.checking` while the controller checks (first evaluation,
// check, Save's check and save as one) and `form.<form>.checked.<n>`
// otherwise, n = how many times checking has ended.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/form_harness.dart';

const prefix = 'form.testForm.check';

Map<String, dynamic>? backend(String op, Map<String, dynamic> vars) => switch (op) {
      'Evaluate' => {
          'evaluateDataForm': {'elements': <dynamic>[]}
        },
      'CheckDataForm' => {'checkDataForm': <dynamic>[]},
      'SaveFormData' => {
          'saveDataFormData': {
            'success': true,
            'error': null,
            'data': {'entityId': 1}
          }
        },
      _ => null,
    };

/// The marker's nodes in the semantics tree (each must be one).
List<SemanticsNode> markerNodes(WidgetTester tester) {
  final found = <SemanticsNode>[];
  bool visit(SemanticsNode n) {
    if (n.identifier.startsWith(prefix)) found.add(n);
    n.visitChildren(visit);
    return true;
  }

  visit(tester.binding.rootPipelineOwner.semanticsOwner?.rootSemanticsNode ??
      RendererBinding.instance.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!);
  return found;
}

/// The marker's test ID in the semantics tree; null when it is not there
/// (a menu or dialog on top hides it).
String? marker(WidgetTester tester) {
  final nodes = markerNodes(tester);
  expect(nodes.length, lessThanOrEqualTo(1));
  return nodes.isEmpty ? null : nodes.single.identifier;
}

/// The marker's test ID as the widget sets it (also while hidden).
String markerWidget(WidgetTester tester) => find
    .byWidgetPredicate((w) => w is Semantics && (w.properties.identifier ?? '').startsWith(prefix))
    .evaluate()
    .map((e) => (e.widget as Semantics).properties.identifier!)
    .single;

int done(String id) => int.parse(id.substring(id.lastIndexOf('.') + 1));

void main() {
  testWidgets('idle after the first evaluation: checked once, no label, no action', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpForm(tester, [element('name', 'inputString')], handler: backend);
    expect(marker(tester), 'form.testForm.checked.1');
    final node = markerNodes(tester).single;
    expect(node.label, isEmpty, reason: 'nothing for a screen reader to read');
    expect(node.value, isEmpty);
    expect(node.getSemanticsData().actions, 0);
    semantics.dispose();
  });

  testWidgets('a form opening: checking until its first evaluation answers', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpForm(tester, [element('name', 'inputString')],
        handler: backend,
        settle: false,
        delay: (op, _) => op == 'Evaluate' ? const Duration(milliseconds: 200) : null);
    expect(marker(tester), 'form.testForm.checking', reason: 'from the first frame on');
    await tester.pump(const Duration(milliseconds: 100));
    expect(marker(tester), 'form.testForm.checking');
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(marker(tester), 'form.testForm.checked.1');
    semantics.dispose();
  });

  testWidgets('Save: checking from the check to the save\'s answer, as one', (tester) async {
    final semantics = tester.ensureSemantics();
    final link = await pumpForm(tester, [element('name', 'inputString')],
        entityId: 1, handler: backend);
    final before = done(marker(tester)!);
    link.delay = (op, _) => switch (op) {
          'CheckDataForm' || 'SaveFormData' => const Duration(milliseconds: 100),
          _ => null,
        };
    await tester.tap(find.text('Submit'));
    await tester.pump();
    expect(marker(tester), 'form.testForm.checking', reason: 'the check of Save runs');
    await tester.pump(const Duration(milliseconds: 110));
    expect(link.calls.map((c) => c.operationName), contains('SaveFormData'));
    expect(marker(tester), 'form.testForm.checking', reason: 'still on between the check and the save');
    await tester.pump(const Duration(milliseconds: 110));
    await tester.pumpAndSettle();
    expect(marker(tester), 'form.testForm.checked.${before + 1}');
    semantics.dispose();
  });

  testWidgets('a check under a closing menu that answers at once still counts', (tester) async {
    final semantics = tester.ensureSemantics();
    final link = await pumpForm(tester, [element('kind', 'select', options: const ['A', 'B'])],
        handler: backend);
    final before = done(marker(tester)!);
    await tester.tap(find.text('kind'));
    await tester.pumpAndSettle();
    final calls = link.calls.length;
    await tester.tap(find.text('B').last);
    await tester.pump();
    expect(link.calls.skip(calls).map((c) => c.operationName), contains('CheckDataForm'));
    // The menu's closing hides the form from the semantics tree; the
    // marker's count tells afterwards that the check ran and ended
    expect(markerWidget(tester), 'form.testForm.checked.${before + 1}');
    await tester.pumpAndSettle();
    expect(marker(tester), 'form.testForm.checked.${before + 1}');
    semantics.dispose();
  });

  testWidgets('the marker moves nothing: the form\'s scroll view fills the stack', (tester) async {
    await pumpForm(tester, [element('name', 'inputString')], handler: backend);
    final form = find.bySemanticsIdentifier('form.testForm');
    final view = tester.getRect(find.ancestor(of: form, matching: find.byType(SingleChildScrollView)).first);
    final stack = tester.getRect(find.ancestor(of: form, matching: find.byType(Stack)).first);
    expect(view, stack, reason: 'the stack passes its constraints through');
    expect(tester.getRect(find.bySemanticsIdentifier(RegExp(r'^form\.testForm\.checked\.'))).size,
        const Size(1, 1));
  });
}
