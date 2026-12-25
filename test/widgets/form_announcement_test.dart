import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/form_harness.dart';
import '../support/finders.dart';

/// Save announces the first message of the form to screen readers, once
/// (Flutter's form did it for its fields; since WB4b2 each element has its
/// own form and the renderer announces, widgetLibrary.md WG9.4).
void main() {
  testWidgets('Submit with a format message and a mandatory one: the first in form order is announced once',
      (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(supportsAnnounce: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpForm(tester, [
      element('amount', 'INPUT_NUMBER'),
      element('name', 'INPUT_STRING', mandatory: true),
    ]);
    await tester.pumpAndSettle();
    await tester.enterText(
        find.descendant(of: byTestId('field.testForm.amount'), matching: find.byType(EditableText)), 'abc');
    await tester.pump();
    tester.takeAnnouncements();

    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(find.text('Not a number'), findsOneWidget);
    expect(find.text('name is mandatory'), findsOneWidget);
    expect(tester.takeAnnouncements().map((a) => a.message), ['Not a number']);

    // only the mandatory one left
    await tester.enterText(
        find.descendant(of: byTestId('field.testForm.amount'), matching: find.byType(EditableText)), '5');
    await tester.pump();
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(tester.takeAnnouncements().map((a) => a.message), ['name is mandatory']);
  });

  testWidgets("the elements' own forms add no semantics node: one node with the role form", (tester) async {
    final handle = tester.ensureSemantics();
    await pumpForm(tester, [
      element('amount', 'INPUT_NUMBER'),
      element('name', 'INPUT_STRING', mandatory: true),
      element('share', 'SLIDER'),
    ]);
    await tester.pumpAndSettle();
    final forms = <SemanticsNode>[];
    void visit(SemanticsNode n) {
      if (n.getSemanticsData().role == SemanticsRole.form) forms.add(n);
      n.visitChildren((c) {
        visit(c);
        return true;
      });
    }
    visit(tester.getSemantics(find.byType(Scaffold)));
    expect(forms, hasLength(1), reason: "the page's form, as before");
    handle.dispose();
  });
}
