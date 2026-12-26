import 'package:cyrodracs_frontend/basic/form_renderer_view.dart';
import 'package:cyrodracs_frontend/core/description.dart';
import 'package:cyrodracs_frontend/models/data_form.dart';
import 'package:cyrodracs_frontend/widgets/widget_registry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_graphql.dart';

/// Element JSON as the app receives it (`DataFormElement.fromJson`).
Map<String, dynamic> element(String key, String type,
        {String? binding,
        List<String> options = const [],
        List<String> reloadOnChangeOf = const [],
        bool mandatory = false,
        String? provider,
        String? renderer,
        bool? editable,
        String? editabilityRule,
        String? bindingProblem}) =>
    {
      'key': key,
      'label': key,
      'type': type,
      'dataBinding': binding ?? key,
      'options': options,
      'reloadOnChangeOf': reloadOnChangeOf,
      'mandatory': mandatory,
      'entityProviderRef': provider,
      'entityRendererRef': renderer,
      // As the startup migration sets it: editable unless dotted
      'editable': editable ?? !(binding ?? key).contains('.'),
      if (editabilityRule != null) 'editabilityRule': {'expressionRef': editabilityRule},
      if (bindingProblem != null) 'bindingProblem': bindingProblem,
    };

/// Answers the form's own requests with empty results: evaluation
/// without element states, no entity options, no grid rows.
Map<String, dynamic>? emptyBackend(String op, Map<String, dynamic> vars) {
  switch (op) {
    case 'Evaluate':
      return {
        'evaluateDataForm': {'elements': <dynamic>[]}
      };
    default:
      return null;
  }
}

/// Pumps a [FormRendererView] for [elements] on a fake backend. The
/// elements are read as today's DataForm and given to the renderer as its
/// description (widgetLibrary.md WG12.3; phase WB4b1). [widgets]: an
/// application's widget registry above the form; [describe] changes the
/// description before the renderer gets it (WG12.2, phase WB8).
Future<FakeLink> pumpForm(
  WidgetTester tester,
  List<Map<String, dynamic>> elements, {
  Map<String, dynamic>? initialValues,
  int? entityId,
  String formCode = 'testForm',
  FakeHandler handler = emptyBackend,
  void Function(Map<String, dynamic>)? onValuesChanged,
  GridActionCallback? onGridAction,
  GridDeleteCallback? onGridDelete,
  Map<String, dynamic>? parentLink,
  Future<bool> Function(Map<String, dynamic>, Map<String, dynamic>)? onBeforeSave,
  void Function(Map<String, dynamic>)? onBaselineReady,
  Map<String, dynamic> contextBindings = const {},
  Set<String>? touched,
  Duration? Function(String operationName, Map<String, dynamic> variables)? delay,
  bool settle = true,
  WidgetRegistry? widgets,
  FormDescription Function(FormDescription description)? describe,
}) async {
  final link = installFakeGraphQl(handler)..delay = delay;
  tester.view.physicalSize = const Size(1400, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final form = DataForm.fromJson({
    'code': formCode,
    'entityValue': 'CAMERA',
    'elements': elements,
  });
  final description = FormDescription.fromDataForm(form);
  Widget app = MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: FormRendererView(
          form: describe == null ? description : describe(description),
          entityId: entityId,
          initialValues: initialValues,
          onValuesChanged: onValuesChanged,
          onGridAction: onGridAction,
          onGridDelete: onGridDelete,
          parentLink: parentLink,
          onBeforeSave: onBeforeSave,
          onBaselineReady: onBaselineReady,
          contextBindings: contextBindings,
          touched: touched,
        ),
      ),
    ),
  );
  // An application's widget registry (widgetLibrary.md WG12.2), as
  // runCyrodracsApp puts it above the app
  if (widgets != null) app = WidgetRegistryScope(registry: widgets, child: app);
  await tester.pumpWidget(app);
  // settle false: only the first frame is drawn (the form's first
  // evaluation not answered yet, when [delay] holds it back)
  if (settle) await tester.pumpAndSettle();
  return link;
}
