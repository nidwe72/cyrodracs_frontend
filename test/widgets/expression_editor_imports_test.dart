import 'package:cyrodracs_frontend/app_config_editor/expression_editor_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';

/// The expression editor shows the import block the backend serves (query
/// expressionImports, separation S3a) instead of a copy in the frontend:
/// "loading imports…" until it arrives, the error if the request fails, and
/// one request shared by all editors of an app run.
void main() {
  const imports = 'import sciens.cyrodracs.expression.*;\n'
      'import sciens.cyrodracs.appconfig.*;\n'
      'import my.app.model.*;\n'
      'import java.util.*;\n'
      'import java.time.*;';

  Map<String, dynamic>? answer(String name, Map<String, dynamic> _) =>
      name == 'ExpressionImports' ? {'expressionImports': imports} : null;

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: ExpressionEditorDialog(
          expressionCode: 'demo',
          expressionType: 'INJECTABLE_SNIPPET',
          baseClass: 'BOOLEAN_VALUE',
          initialSource: 'setResult(true);',
        ),
      ),
    ));
  }

  testWidgets('loading first, then the served import block', (tester) async {
    final link = installFakeGraphQl(answer);
    link.delay = (_, __) => const Duration(milliseconds: 50);
    await pump(tester);
    await tester.pump();
    expect(find.text('loading imports…'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('loading imports…'), findsNothing);
    expect(find.text(imports), findsOneWidget);
    expect(link.calls.where((c) => c.operationName == 'ExpressionImports'), hasLength(1));
  });

  testWidgets('a failing answer shows the error instead of the imports', (tester) async {
    installFakeGraphQl((name, _) => null);
    await pump(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('Imports not loaded'), findsOneWidget);
  });

  testWidgets('two editors share one request', (tester) async {
    final link = installFakeGraphQl(answer);
    await pump(tester);
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await pump(tester);
    await tester.pumpAndSettle();
    expect(find.text(imports), findsOneWidget);
    expect(link.calls.where((c) => c.operationName == 'ExpressionImports'), hasLength(1));
  });
}
