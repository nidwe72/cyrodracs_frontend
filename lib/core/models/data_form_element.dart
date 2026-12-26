/// The kinds of form element the frontend can draw.
enum DataFormElementType {
  /// A single-line text input.
  inputString,
  /// A number input.
  inputNumber,
  /// An email address input.
  inputEmail,
  /// A password input.
  inputPassword,
  /// A multi-line text input.
  textarea,
  /// A choice of one value from a list.
  select,
  /// A choice of several values from a list.
  multiSelect,
  /// A group of checkboxes for several values.
  checkboxGroup,
  /// A group of radio buttons for one value.
  radioGroup,
  /// A single checkbox.
  checkbox,
  /// An on/off switch.
  toggle,
  /// A date picker.
  datePicker,
  /// A time picker.
  timePicker,
  /// A date-and-time picker.
  dateTimePicker,
  /// A picker for a date range.
  dateRangePicker,
  /// A slider over a number range.
  slider,
  /// A star rating.
  rating,
  /// A year-and-month picker.
  datePickerYearMonth,
  /// A year picker.
  yearPicker,
  /// A choice of one related entity.
  entitySelect,
  /// A table of child records.
  grid,
  // Display widgets (widgetLibrary.md WG8.1, phase WB6): they show the
  // bound value and never write it; their colour role is the element's tone.
  /// A message box.
  alert,
  /// A small badge.
  badge,
  /// A chip.
  chip,
  /// A card.
  card,
  /// A coloured status dot.
  statusDot,
}

/// The display element types (widgetLibrary.md WG8.1): shown, never
/// written (the backend's `DataFormElementType.display()`).
const displayElementTypes = {
  DataFormElementType.alert,
  DataFormElementType.badge,
  DataFormElementType.chip,
  DataFormElementType.card,
  DataFormElementType.statusDot,
};

/// Converts a backend type value (`DATE_PICKER__YEAR_MONTH`) to the
/// camelCase name of [DataFormElementType] (`datePickerYearMonth`).
String screamingToCamelCase(String screaming) {
  final parts = screaming.toLowerCase().split('_').where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '';
  return parts.first +
      parts.skip(1).map((p) => p[0].toUpperCase() + p.substring(1)).join();
}

/// The element type for a backend value (`INPUT_STRING`) or a camelCase
/// name (`inputString`); null when the frontend does not know it.
DataFormElementType? parseElementType(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  final name = raw.contains('_') || raw == raw.toUpperCase() ? screamingToCamelCase(raw) : raw;
  for (final t in DataFormElementType.values) {
    if (t.name == name) return t;
  }
  return null;
}

/// A column of a GRID element's table.
class GridTableColumn {
  /// The attribute the column shows.
  final String key;
  /// The column's header text.
  final String header;
  /// The code of the entity renderer that shows the column's entities, if any.
  final String? entityRendererRef;

  /// Creates a column with the given key and header.
  const GridTableColumn({
    required this.key,
    required this.header,
    this.entityRendererRef,
  });
}

/// One element of a configured form, as the backend sends it.
class DataFormElement {
  /// The element's code, unique within its form.
  final String key;
  /// The label shown with the element.
  final String label;
  /// The element's type, which picks its widget.
  final DataFormElementType type;
  /// The attribute path the element is bound to; null or empty means its key.
  final String? dataBinding;
  /// The DB id of the configuration object holding the data binding, if known.
  final int? dataBindingNodeId;
  /// The code of the entity provider that lists the element's choices.
  final String? entityProviderRef;
  /// The DB id of the configuration object holding the provider reference, if known.
  final int? entityProviderRefNodeId;
  /// The code of the entity renderer that shows the element's entities.
  final String? entityRendererRef;
  /// The DB id of the configuration object holding the renderer reference, if known.
  final int? entityRendererRefNodeId;
  /// The fixed choices of the element, for example an enum's constants.
  final List<String> options;
  /// The element's width in columns of the twelve-column form grid.
  final int cols;
  /// Whether the element starts a new row in the form grid.
  final bool breakBefore;
  /// The lowest allowed value (for example of a slider), if any.
  final double? min;
  /// The highest allowed value (for example of a slider), if any.
  final double? max;
  /// The number of text rows (for example of a text area), if set.
  final int? rows;
  /// GRID only: the columns of the table.
  final List<GridTableColumn> tableColumns;
  /// The codes of sibling elements whose change reloads this element.
  final List<String> reloadOnChangeOf;
  /// Whether the element needs a value before the form saves.
  final bool mandatory;
  /// May the form write this element? Always stored in the configuration
  /// (editability); [editabilityExpressionRef] decides per record instead.
  final bool editable;
  /// The code of the expression that decides editability per record, if any.
  final String? editabilityExpressionRef;
  /// Set when the data binding names no attribute (from the backend's
  /// integrity check): the form shows the problem instead of a field.
  final String? bindingProblem;
  /// GRID only: the reference of the row entity that points to the edited
  /// record (`gridElement.md` G9). The child form opened by "+" or edit
  /// shows the element bound to it locked; the server sets it.
  final String? parentReference;
  /// GRID only: the form a row opens in ("+" and edit), like a list
  /// view's dataFormRef; [allowAdd] false hides "+", edit stays (G9.6).
  final String? dataFormRef;
  /// GRID only: whether the table offers "+" to add a row.
  final bool allowAdd;
  /// GRID only: the title of [dataFormRef] (its label, else its code),
  /// for the "+" tooltip and the breadcrumb.
  final String? rowFormLabel;
  /// Set when the configured type is unknown to the frontend (or missing):
  /// the raw value, shown in a placeholder instead of a field.
  final String? unknownType;
  /// Display types only: the colour role as configured (`WARNING`), null =
  /// neutral (widgetLibrary.md WG8.1).
  final String? tone;

  /// The attribute path the element reads and writes: its data binding,
  /// else its key.
  String get bindingPath =>
      (dataBinding != null && dataBinding!.isNotEmpty) ? dataBinding! : key;

  /// The one rule "may the form write this element?"; the backend has the
  /// same rule (`DataFormElement.canWrite`): the element's [editable]
  /// value, or, with an editability rule, true here and decided per record
  /// by the evaluation (`ElementState.editable`). An editable dotted
  /// binding (`producer.company.foundedYear`) writes through to the related
  /// record. Grids and unknown types have no value; display types are never
  /// written.
  bool get isWritable =>
      type != DataFormElementType.grid &&
      !displayElementTypes.contains(type) &&
      unknownType == null &&
      bindingProblem == null &&
      (editabilityExpressionRef != null || editable);

  /// A read-only table: a GRID whose [editable] is false offers no "+", no
  /// edit and no delete; it only shows its rows (`gridElement.md` G9.8.4).
  /// The backend has the same rule (`DataFormElement.isReadOnlyGrid`).
  bool get isReadOnlyGrid => type == DataFormElementType.grid && !editable;

  /// Creates an element; only [key], [label] and [type] are required.
  const DataFormElement({
    required this.key,
    required this.label,
    required this.type,
    this.dataBinding,
    this.dataBindingNodeId,
    this.entityProviderRef,
    this.entityProviderRefNodeId,
    this.entityRendererRef,
    this.entityRendererRefNodeId,
    this.options = const [],
    this.cols = 12,
    this.breakBefore = false,
    this.min,
    this.max,
    this.rows,
    this.tableColumns = const [],
    this.reloadOnChangeOf = const [],
    this.mandatory = false,
    this.editable = false,
    this.editabilityExpressionRef,
    this.bindingProblem,
    this.parentReference,
    this.dataFormRef,
    this.allowAdd = true,
    this.rowFormLabel,
    this.unknownType,
    this.tone,
  });

  /// Builds an element from its configured type value; an unknown or
  /// missing type gives a placeholder element ([unknownType]).
  static ({DataFormElementType type, String? unknownType}) resolveType(String? raw) {
    final t = parseElementType(raw);
    return t != null
        ? (type: t, unknownType: null)
        : (type: DataFormElementType.inputString, unknownType: raw ?? '(none)');
  }

  /// Reads an element from the backend's JSON.
  factory DataFormElement.fromJson(Map<String, dynamic> json) {
    final resolved = resolveType(json['type'] as String?);
    return DataFormElement(
      key: json['key'] as String,
      label: json['label'] as String,
      type: resolved.type,
      unknownType: resolved.unknownType,
      dataBinding: json['dataBinding'] as String?,
      dataBindingNodeId: (json['dataBindingNodeId'] as num?)?.toInt(),
      entityProviderRef: json['entityProviderRef'] as String?,
      entityProviderRefNodeId: (json['entityProviderRefNodeId'] as num?)?.toInt(),
      entityRendererRef: json['entityRendererRef'] as String?,
      entityRendererRefNodeId: (json['entityRendererRefNodeId'] as num?)?.toInt(),
      options: (json['options'] as List<dynamic>?)?.cast<String>() ?? [],
      cols: json['cols'] as int? ?? 12,
      breakBefore: json['breakBefore'] as bool? ?? false,
      min: (json['min'] as num?)?.toDouble(),
      max: (json['max'] as num?)?.toDouble(),
      rows: json['rows'] as int?,
      tableColumns: ((json['tableColumns'] as List<dynamic>?) ?? [])
          .map((c) {
            final m = c as Map<String, dynamic>;
            return GridTableColumn(
              key: m['key'] as String,
              header: m['header'] as String,
              entityRendererRef: m['entityRendererRef'] as String?,
            );
          })
          .toList(),
      reloadOnChangeOf: (json['reloadOnChangeOf'] as List<dynamic>?)?.cast<String>() ?? [],
      mandatory: json['mandatory'] as bool? ?? false,
      editable: json['editable'] as bool? ?? false,
      editabilityExpressionRef:
          (json['editabilityRule'] as Map<String, dynamic>?)?['expressionRef'] as String?,
      bindingProblem: json['bindingProblem'] as String?,
      parentReference: json['parentReference'] as String?,
      dataFormRef: json['dataFormRef'] as String?,
      allowAdd: json['allowAdd'] as bool? ?? true,
      rowFormLabel: json['rowFormLabel'] as String?,
      tone: json['tone'] as String?,
    );
  }
}
