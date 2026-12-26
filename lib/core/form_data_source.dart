// Where a form's data comes from (widgetLibrary.md WG5.1): the renderer
// never calls the server itself; it gets a FormDataSource with load, save,
// check, evaluate, candidates (for selects) and rows (for grids).
// Implementations: EntityFormDataSource in the binding
// (lib/basic/entity_form_data_source.dart: app forms, today's GraphQL calls
// byte for byte, phase WB4a); ConfigNodeDataSource for a config node
// (lib/app_config_editor/config_node_data_source.dart, phase WB5b).
// Since WB3b the form grid (lib/widgets/grid/form_grid.dart) fills its
// stored rows through [FormDataSource.rows] (values, sort, filter, page)
// and reads its column filters and the paths of pending rows here too.

import 'models/column_filter_meta.dart';

/// The evaluation answer for one element (`expressions.md` E3.5): what
/// today's ElementState carries; [json] keeps the whole answer (options,
/// label, missing, searchable, totalCount) for the binding.
class ElementEvaluation {
  /// Whether the element is shown.
  final bool visible;

  /// Result of the element's editability rule; null without a rule.
  final bool? editable;

  /// Whether [value] is meant (a read-only dotted element's value; then
  /// null means "empty").
  final bool hasValue;
  /// The element's value; meant only when [hasValue] is true.
  final Object? value;
  /// The whole answer as it arrived.
  final Map<String, Object?> json;

  /// The binding's own form of the answer (the app forms' ElementState),
  /// kept as it arrived so the screen need not parse [json] again.
  final Object? detail;

  /// A note on the element that does not block Save: a config form's
  /// problem of the stored configuration (the checker's issue of the node,
  /// WG5.1); shown under the field while it has no message of its own.
  /// App forms leave it null.
  final String? message;

  /// Creates an evaluation; by default visible, without a value.
  const ElementEvaluation(
      {this.visible = true,
      this.editable,
      this.hasValue = false,
      this.value,
      this.json = const {},
      this.detail,
      this.message});

  /// Reads an evaluation from the server's answer map [json].
  factory ElementEvaluation.fromJson(Map<String, Object?> json) => ElementEvaluation(
        visible: json['visible'] as bool? ?? true,
        editable: json['editable'] as bool?,
        hasValue: json['hasValue'] as bool? ?? false,
        value: json['value'],
        json: json,
      );
}

/// One page of a list: candidates of a select or rows of a grid.
class ListPage {
  /// The items of this page, as maps.
  final List<Map<String, Object?>> items;

  /// All matches over all pages.
  final int total;

  /// All rows without the user's filter (a grid's "(N of M)" badge,
  /// `gridElement.md` G1.6.9); null when the source does not say.
  final int? unfilteredTotal;

  /// The provider of a list asked by name filters by expression, which
  /// needs a form: without one that part was left out (widgetLibrary.md
  /// WG5.2), so the list may hold more than a form's select shows.
  final bool formFiltered;

  /// Creates a page of [items]; [total] defaults to their count.
  ListPage(this.items, {int? total, this.unfilteredTotal, this.formFiltered = false})
      : total = total ?? items.length;
}

/// The sort of a list by one field (`columnFilters.md` CF2): what a grid
/// header's sort glyph says.
class ListSort {
  /// The field sorted by.
  final String field;
  /// Whether the sort is ascending.
  final bool ascending;
  /// Creates a sort by [field], ascending unless told otherwise.
  const ListSort(this.field, {this.ascending = true});
}

/// The data of a form (WG5.1): load, save, check, evaluate, candidates and rows.
abstract interface class FormDataSource {
  /// The values of record [entityId]; null when there is none.
  Future<Map<String, Object?>?> load(Object? entityId);

  /// Saves [values] (of record [entityId], null for a new one); the saved
  /// record's values. Throws when the server refuses.
  Future<Map<String, Object?>> save(Map<String, Object?> values, {Object? entityId});

  /// The check (`validity.md` VR3.3): messages by element key.
  Future<Map<String, String>> check(Map<String, Object?> values, {Object? entityId});

  /// The evaluation (`expressions.md` E3.5): states of the affected
  /// elements by key.
  Future<Map<String, ElementEvaluation>> evaluate(Map<String, Object?> values,
      {String? changedElement, Object? entityId});

  /// Candidates of select [elementKey] for the current [values].
  Future<ListPage> candidates(String elementKey, Map<String, Object?> values,
      {String search = '', int page = 0});

  /// Rows of grid [elementKey] of record [entityId] (widgetLibrary.md
  /// WG4.1: they fill the grid's list model). [values] are the form's
  /// values (context bindings and the parent's fields the grid's filter
  /// may name), [sort] the user's sort, [filter] the user's column
  /// filters as a filter tree (`columnFilters.md` CF1: `AND_GROUP` of
  /// `COMPARISON`s), [page] and [pageSize] a page; no [pageSize] = all
  /// rows (`gridElement.md` G1.6.4).
  Future<ListPage> rows(String elementKey,
      {Object? entityId,
      Map<String, Object?> values = const {},
      ListSort? sort,
      Map<String, Object?>? filter,
      int page = 0,
      int? pageSize});

  /// The column filters of grid [elementKey] (`columnFilters.md` CF1):
  /// which columns can be filtered and how.
  Future<List<ColumnFilterMeta>> columnFilters(String elementKey);

  /// The values of the dotted columns of pending rows (`gridElement.md`
  /// G7.8): for each [directValues] entry (`pendingRowIndex`, `fieldName`,
  /// `id`) and each of [pathColumns] (`columnKey`, `rendererRef`) the
  /// answer `pendingRowIndex`, `columnKey`, `leafId`, `displayValue`.
  Future<List<Map<String, Object?>>> resolvePendingPaths(String elementKey,
      {required List<Map<String, Object?>> directValues,
      required List<Map<String, Object?>> pathColumns});
}
