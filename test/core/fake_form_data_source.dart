// A FormDataSource for the core's tests (widgetLibrary.md WG5.1): every
// call waits on a Completer the test completes, so answers can arrive in
// any order.
import 'dart:async';

import 'package:cyrodracs_frontend/core/form_data_source.dart';

class FakeCall<T> {
  final Map<String, Object?> values;
  final String? changedElement;
  final Completer<T> answer = Completer<T>();
  FakeCall(this.values, [this.changedElement]);
}

class FakeFormDataSource implements FormDataSource {
  final Map<String, Object?>? record;
  FakeFormDataSource({this.record});

  final List<FakeCall<Map<String, String>>> checks = [];
  final List<FakeCall<Map<String, ElementEvaluation>>> evaluations = [];
  final List<Map<String, Object?>> saved = [];

  @override
  Future<Map<String, Object?>?> load(Object? entityId) async => record;

  @override
  Future<Map<String, Object?>> save(Map<String, Object?> values, {Object? entityId}) async {
    saved.add(Map.of(values));
    return Map.of(values);
  }

  @override
  Future<Map<String, String>> check(Map<String, Object?> values, {Object? entityId}) {
    final call = FakeCall<Map<String, String>>(Map.of(values));
    checks.add(call);
    return call.answer.future;
  }

  @override
  Future<Map<String, ElementEvaluation>> evaluate(Map<String, Object?> values,
      {String? changedElement, Object? entityId}) {
    final call = FakeCall<Map<String, ElementEvaluation>>(Map.of(values), changedElement);
    evaluations.add(call);
    return call.answer.future;
  }

  @override
  Future<ListPage> candidates(String elementKey, Map<String, Object?> values,
          {String search = '', int page = 0}) async =>
      ListPage([
        {'id': 1, 'label': '$elementKey 1'},
      ]);

  @override
  Future<ListPage> rows(String elementKey, {Object? entityId}) async => ListPage(const []);
}
