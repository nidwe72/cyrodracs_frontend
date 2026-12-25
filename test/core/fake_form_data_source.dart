// A FormDataSource for the core's tests (widgetLibrary.md WG5.1): every
// call waits on a Completer the test completes, so answers can arrive in
// any order.
import 'dart:async';

import 'package:cyrodracs_frontend/core/form_data_source.dart';
import 'package:cyrodracs_frontend/core/models/column_filter_meta.dart';

class FakeCall<T> {
  final Map<String, Object?> values;
  final String? changedElement;
  final Completer<T> answer = Completer<T>();
  FakeCall(this.values, [this.changedElement]);
}

/// One rows() call, as the grid made it.
class FakeRowsCall {
  final String elementKey;
  final Object? entityId;
  final Map<String, Object?> values;
  final ListSort? sort;
  final Map<String, Object?>? filter;
  final int page;
  final int? pageSize;
  FakeRowsCall(this.elementKey, this.entityId, this.values, this.sort, this.filter, this.page,
      this.pageSize);
}

class FakeFormDataSource implements FormDataSource {
  final Map<String, Object?>? record;

  /// Stored rows by grid key; rows() answers them (filtered by
  /// [rowFilter] when given), with [unfilteredTotal] as the badge's M.
  final Map<String, List<Map<String, Object?>>> gridRows;

  /// Column filters by grid key.
  final Map<String, List<ColumnFilterMeta>> gridColumns;

  /// Applies a call's filter and sort to the stored rows; null = as stored.
  final List<Map<String, Object?>> Function(FakeRowsCall call, List<Map<String, Object?>> rows)?
      rowFilter;

  FakeFormDataSource(
      {this.record, this.gridRows = const {}, this.gridColumns = const {}, this.rowFilter});

  final List<FakeCall<Map<String, String>>> checks = [];
  final List<FakeCall<Map<String, ElementEvaluation>>> evaluations = [];
  final List<Map<String, Object?>> saved = [];
  final List<FakeRowsCall> rowsCalls = [];
  final List<List<Map<String, Object?>>> pathCalls = [];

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
  Future<ListPage> rows(String elementKey,
      {Object? entityId,
      Map<String, Object?> values = const {},
      ListSort? sort,
      Map<String, Object?>? filter,
      int page = 0,
      int? pageSize}) async {
    final call = FakeRowsCall(elementKey, entityId, Map.of(values), sort, filter, page, pageSize);
    rowsCalls.add(call);
    final all = gridRows[elementKey] ?? const [];
    var items = rowFilter == null ? List.of(all) : rowFilter!(call, all);
    final total = items.length;
    if (pageSize != null) items = items.skip(page * pageSize).take(pageSize).toList();
    return ListPage(items, total: total, unfilteredTotal: all.length);
  }

  @override
  Future<List<ColumnFilterMeta>> columnFilters(String elementKey) async =>
      gridColumns[elementKey] ?? const [];

  @override
  Future<List<Map<String, Object?>>> resolvePendingPaths(String elementKey,
      {required List<Map<String, Object?>> directValues,
      required List<Map<String, Object?>> pathColumns}) async {
    pathCalls.add(directValues);
    return const [];
  }
}
