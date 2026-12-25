// Where a form's data comes from (widgetLibrary.md WG5.1): the renderer
// never calls the server itself; it gets a FormDataSource with load, save,
// check, evaluate, candidates (for selects) and rows (for grids).
// Implementations: EntityFormDataSource in the binding
// (lib/basic/entity_form_data_source.dart: app forms, today's GraphQL calls
// byte for byte, phase WB4a); ConfigNodeDataSource (config forms) later.

/// The evaluation answer for one element (`expressions.md` E3.5): what
/// today's ElementState carries; [json] keeps the whole answer (options,
/// label, missing, searchable, totalCount) for the binding.
class ElementEvaluation {
  final bool visible;

  /// Result of the element's editability rule; null without a rule.
  final bool? editable;

  /// Whether [value] is meant (a read-only dotted element's value; then
  /// null means "empty").
  final bool hasValue;
  final Object? value;
  final Map<String, Object?> json;

  /// The binding's own form of the answer (the app forms' ElementState),
  /// kept as it arrived so the screen need not parse [json] again.
  final Object? detail;

  const ElementEvaluation(
      {this.visible = true,
      this.editable,
      this.hasValue = false,
      this.value,
      this.json = const {},
      this.detail});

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
  final List<Map<String, Object?>> items;

  /// All matches over all pages.
  final int total;

  ListPage(this.items, {int? total}) : total = total ?? items.length;
}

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

  /// Rows of grid [elementKey] of record [entityId].
  Future<ListPage> rows(String elementKey, {Object? entityId});
}
