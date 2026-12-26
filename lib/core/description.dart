// Element and form descriptions v1 (widgetLibrary.md WG2 layer 2, WG12.3):
// plain objects, serialisable as JSON. v1 is today's DataFormElement field
// for field plus `v` (= 1), `widget` and `renderer`. Loading a DataForm
// into descriptions is a 1:1 mapping ([FormDescription.fromDataForm],
// [ElementDescription.fromDataFormElement]) with a round-trip test.
//
// widget: the widget the renderer draws; for configured elements the
// element type's name (`entitySelect`). renderer: how an item looks
// (WG4.2); configured elements keep theirs in entityRendererRef, so it is
// null for them in v1.

import 'list_source.dart';
import 'models/data_form.dart';
import 'models/data_form_element.dart';

/// The description of one form element (widgetLibrary.md WG2 layer 2).
class ElementDescription {
  /// The version of the description format.
  static const int version = 1;

  /// The element's code, unique within its form.
  final String key;
  /// The label shown with the element.
  final String label;
  /// The element's type, which picks its widget.
  final DataFormElementType type;
  /// The widget the renderer draws; defaults to the type's name.
  final String widget;
  /// How an item looks; null for configured elements in v1.
  final String? renderer;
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
  /// May the form write this element (its stored editability)?
  final bool editable;
  /// The code of the expression that decides editability per record, if any.
  final String? editabilityExpressionRef;
  /// Set when the data binding names no attribute; the form shows the problem instead of a field.
  final String? bindingProblem;
  /// GRID only: the reference of the row entity that points to the edited record.
  final String? parentReference;
  /// GRID only: the code of the form a row opens in.
  final String? dataFormRef;
  /// GRID only: whether the table offers "+" to add a row.
  final bool allowAdd;
  /// GRID only: the title of the row form, for the "+" tooltip and the breadcrumb.
  final String? rowFormLabel;
  /// Set when the configured type is unknown to the frontend: the raw value.
  final String? unknownType;

  /// A select offers "(none)" (configured selects always do); a coded
  /// select whose value is never empty sets it false (WG6).
  final bool noneOption;

  /// Display types only (widgetLibrary.md WG8.1): the colour role as
  /// configured (`WARNING`); null = neutral. In JSON only when set.
  final String? tone;

  /// Creates a description; [widget] defaults to the name of [type].
  ElementDescription({
    required this.key,
    required this.label,
    required this.type,
    String? widget,
    this.renderer,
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
    this.noneOption = true,
    this.tone,
  }) : widget = widget ?? type.name;

  /// The attribute path the element reads and writes: its data binding,
  /// else its key (the rule of [DataFormElement.bindingPath]).
  String get bindingPath =>
      (dataBinding != null && dataBinding!.isNotEmpty) ? dataBinding! : key;

  /// Where the element's list comes from (widgetLibrary.md WG5.3): none
  /// without a provider; a configured element (no [renderer] in v1, its
  /// renderer is [entityRendererRef]) asks by element
  /// ([ElementCandidates] of [formCode]); a coded element that names a
  /// [renderer] asks its provider by name ([ProviderList]).
  ListSource? listSource(String formCode) {
    final provider = entityProviderRef;
    if (provider == null || provider.isEmpty) return null;
    final r = renderer;
    if (r != null && r.isNotEmpty) return ProviderList(provider, r);
    return ElementCandidates(formCode, key);
  }

  /// May the form write this element? The rule of
  /// [DataFormElement.isWritable] (and the backend's `canWrite`).
  bool get isWritable =>
      type != DataFormElementType.grid &&
      !displayElementTypes.contains(type) &&
      unknownType == null &&
      bindingProblem == null &&
      (editabilityExpressionRef != null || editable);

  /// A read-only table (`gridElement.md` G9.8.4), the rule of
  /// [DataFormElement.isReadOnlyGrid].
  bool get isReadOnlyGrid => type == DataFormElementType.grid && !editable;

  /// The description of a configured element: field for field.
  factory ElementDescription.fromDataFormElement(DataFormElement e) => ElementDescription(
        key: e.key,
        label: e.label,
        type: e.type,
        dataBinding: e.dataBinding,
        dataBindingNodeId: e.dataBindingNodeId,
        entityProviderRef: e.entityProviderRef,
        entityProviderRefNodeId: e.entityProviderRefNodeId,
        entityRendererRef: e.entityRendererRef,
        entityRendererRefNodeId: e.entityRendererRefNodeId,
        options: e.options,
        cols: e.cols,
        breakBefore: e.breakBefore,
        min: e.min,
        max: e.max,
        rows: e.rows,
        tableColumns: e.tableColumns,
        reloadOnChangeOf: e.reloadOnChangeOf,
        mandatory: e.mandatory,
        editable: e.editable,
        editabilityExpressionRef: e.editabilityExpressionRef,
        bindingProblem: e.bindingProblem,
        parentReference: e.parentReference,
        dataFormRef: e.dataFormRef,
        allowAdd: e.allowAdd,
        rowFormLabel: e.rowFormLabel,
        unknownType: e.unknownType,
        tone: e.tone,
      );

  /// Back to today's model (the renderer reads descriptions since WB4b1).
  DataFormElement toDataFormElement() => DataFormElement(
        key: key,
        label: label,
        type: type,
        dataBinding: dataBinding,
        dataBindingNodeId: dataBindingNodeId,
        entityProviderRef: entityProviderRef,
        entityProviderRefNodeId: entityProviderRefNodeId,
        entityRendererRef: entityRendererRef,
        entityRendererRefNodeId: entityRendererRefNodeId,
        options: options,
        cols: cols,
        breakBefore: breakBefore,
        min: min,
        max: max,
        rows: rows,
        tableColumns: tableColumns,
        reloadOnChangeOf: reloadOnChangeOf,
        mandatory: mandatory,
        editable: editable,
        editabilityExpressionRef: editabilityExpressionRef,
        bindingProblem: bindingProblem,
        parentReference: parentReference,
        dataFormRef: dataFormRef,
        allowAdd: allowAdd,
        rowFormLabel: rowFormLabel,
        unknownType: unknownType,
        tone: tone,
      );

  /// The description as v1 JSON.
  Map<String, Object?> toJson() => {
        'v': version,
        'key': key,
        'label': label,
        'type': type.name,
        'widget': widget,
        'renderer': renderer,
        'dataBinding': dataBinding,
        'dataBindingNodeId': dataBindingNodeId,
        'entityProviderRef': entityProviderRef,
        'entityProviderRefNodeId': entityProviderRefNodeId,
        'entityRendererRef': entityRendererRef,
        'entityRendererRefNodeId': entityRendererRefNodeId,
        'options': options,
        'cols': cols,
        'breakBefore': breakBefore,
        'min': min,
        'max': max,
        'rows': rows,
        'tableColumns': [
          for (final c in tableColumns)
            {'key': c.key, 'header': c.header, 'entityRendererRef': c.entityRendererRef},
        ],
        'reloadOnChangeOf': reloadOnChangeOf,
        'mandatory': mandatory,
        'editable': editable,
        'editabilityExpressionRef': editabilityExpressionRef,
        'bindingProblem': bindingProblem,
        'parentReference': parentReference,
        'dataFormRef': dataFormRef,
        'allowAdd': allowAdd,
        'rowFormLabel': rowFormLabel,
        'unknownType': unknownType,
        if (!noneOption) 'noneOption': false,
        if (tone != null) 'tone': tone,
      };

  /// Reads a v1 description. Throws a [FormatException] on another
  /// version or an unknown type.
  factory ElementDescription.fromJson(Map<String, Object?> json) {
    final v = json['v'];
    if (v != version) throw FormatException('element description v$v, expected v$version');
    final type = parseElementType(json['type'] as String?);
    if (type == null) throw FormatException('unknown element type ${json['type']}');
    List<String> strings(Object? list) => [...?(list as List?)?.cast<String>()];
    return ElementDescription(
      key: json['key'] as String,
      label: json['label'] as String,
      type: type,
      widget: json['widget'] as String?,
      renderer: json['renderer'] as String?,
      dataBinding: json['dataBinding'] as String?,
      dataBindingNodeId: (json['dataBindingNodeId'] as num?)?.toInt(),
      entityProviderRef: json['entityProviderRef'] as String?,
      entityProviderRefNodeId: (json['entityProviderRefNodeId'] as num?)?.toInt(),
      entityRendererRef: json['entityRendererRef'] as String?,
      entityRendererRefNodeId: (json['entityRendererRefNodeId'] as num?)?.toInt(),
      options: strings(json['options']),
      cols: (json['cols'] as num?)?.toInt() ?? 12,
      breakBefore: json['breakBefore'] as bool? ?? false,
      min: (json['min'] as num?)?.toDouble(),
      max: (json['max'] as num?)?.toDouble(),
      rows: (json['rows'] as num?)?.toInt(),
      tableColumns: [
        for (final c in (json['tableColumns'] as List?) ?? const [])
          GridTableColumn(
            key: (c as Map)['key'] as String,
            header: c['header'] as String,
            entityRendererRef: c['entityRendererRef'] as String?,
          ),
      ],
      reloadOnChangeOf: strings(json['reloadOnChangeOf']),
      mandatory: json['mandatory'] as bool? ?? false,
      editable: json['editable'] as bool? ?? false,
      editabilityExpressionRef: json['editabilityExpressionRef'] as String?,
      bindingProblem: json['bindingProblem'] as String?,
      parentReference: json['parentReference'] as String?,
      dataFormRef: json['dataFormRef'] as String?,
      allowAdd: json['allowAdd'] as bool? ?? true,
      rowFormLabel: json['rowFormLabel'] as String?,
      unknownType: json['unknownType'] as String?,
      noneOption: json['noneOption'] as bool? ?? true,
      tone: json['tone'] as String?,
    );
  }
}

/// A form: its code, its entity and its element descriptions (WG12.3).
class FormDescription {
  /// The version of the description format.
  static const int version = 1;

  /// The form's code.
  final String? code;
  /// The entity the form edits; null or empty for a form without one.
  final String? entityValue;
  /// The descriptions of the form's elements, in order.
  final List<ElementDescription> elements;

  /// Creates a form description with the given [code] and [elements].
  const FormDescription(this.code, {this.entityValue, required this.elements});

  /// Whether the form edits an entity (the rule of [DataForm.hasEntity]).
  bool get hasEntity => entityValue != null && entityValue!.isNotEmpty;

  /// The description of a configured form: field for field.
  factory FormDescription.fromDataForm(DataForm form) => FormDescription(
        form.code,
        entityValue: form.entityValue,
        elements: [for (final e in form.elements) ElementDescription.fromDataFormElement(e)],
      );

  /// Back to today's model.
  DataForm toDataForm() => DataForm(
        code: code,
        entityValue: entityValue,
        elements: [for (final e in elements) e.toDataFormElement()],
      );

  /// The description as v1 JSON.
  Map<String, Object?> toJson() => {
        'v': version,
        'code': code,
        'entityValue': entityValue,
        'elements': [for (final e in elements) e.toJson()],
      };

  /// Reads a v1 form description. Throws a [FormatException] on another version.
  factory FormDescription.fromJson(Map<String, Object?> json) {
    final v = json['v'];
    if (v != version) throw FormatException('form description v$v, expected v$version');
    return FormDescription(
      json['code'] as String?,
      entityValue: json['entityValue'] as String?,
      elements: [
        for (final e in (json['elements'] as List?) ?? const [])
          ElementDescription.fromJson((e as Map).cast<String, Object?>()),
      ],
    );
  }
}
