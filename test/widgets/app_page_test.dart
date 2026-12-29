// An application's own screen in the App tab's menu (AppPage, phase 1b-7):
// a menu entry below the configured views, opened like a view, under the
// stack path.
import 'package:cyrodracs_frontend/cyrodracs_frontend.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/finders.dart';

void main() {
  testWidgets('an app page is a menu entry below the views and opens under the stack path', (tester) async {
    await pumpApp(tester, AppBackend(), pages: [
      AppPage(code: 'playground', label: 'Renderer playground', builder: (context) => const Text('the playground')),
    ]);
    expect(byTestId('menu.playground'), findsOneWidget);
    expect(find.text('Renderer playground'), findsOneWidget);
    final events = tester.getTopLeft(byTestId('menu.events'));
    final playground = tester.getTopLeft(byTestId('menu.playground'));
    expect(playground.dy, greaterThan(events.dy), reason: 'below the configured views');
    expect(find.text('the playground'), findsNothing);

    await openMenu(tester, 'playground');
    expect(find.text('the playground'), findsOneWidget);
    expect(find.descendant(of: byTestId('path.0'), matching: find.text('Renderer playground')), findsOneWidget);

    await openMenu(tester, 'events');
    expect(find.text('the playground'), findsNothing, reason: 'another entry replaces the page');
  });
}
