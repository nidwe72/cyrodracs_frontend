// Element and form descriptions (widgetLibrary.md WG2 layer 2, WG12.3):
// plain objects, serialisable as JSON. An element description (v1) is
// today's DataFormElement field for field plus `v` (= 1), `widget` and
// `renderer`. A form description is a tree since v2 (renderables.md
// RN15.10, phase 3-4): the form, its content slot, the slot's layout (a
// FormLayout, which stacks the fields in a form, P103 A) and the slot's
// pieces, the input fields and tables as element descriptions. A v1 form
// description (a flat element list, as code-written forms and apps build
// it) is read as a form with one content slot and one FormLayout.
// Loading a DataForm into descriptions is a 1:1 mapping
// ([FormDescription.fromDataForm], [ElementDescription.fromDataFormElement])
// with a round-trip test.
//
// widget: the widget the renderer draws; for configured elements the
// element type's name (`entitySelect`). renderer: how an item looks
// (WG4.2); configured elements keep theirs in entityRendererRef, so it is
// null for them in v1.
//
// Since phase 3-7 (renderables.md RN15.16 "3-7 built", P97 A) a form also
// has its actions ([FormDescription.actions]): the actions slot the server
// fills from the form's flags Save and Delete, and an Action stored in the
// content is an [ActionDescription] node. A description without actions
// (v1, a code-written form, a server before 0.9.0) has the one Save.
//
// Since phase 3-8 (renderables.md RN15.16 "3-8 built", P18 A, P32 A) a table
// has its slots: [ElementDescription.tableActions] and
// [ElementDescription.tableRowActions] (the framework's Add, Edit and Delete
// from the table's flags, then stored extra Actions; null: as before 3-8,
// from the callbacks alone) and the pieces of its title, empty and footer
// slots ([ElementDescription.tableTitle] …), filled by the evaluation under
// their codes like display pieces.

import 'list_source.dart';
import 'models/data_form.dart';
import 'models/data_form_element.dart';

/// A node of a form's content (renderables.md RN15.10, RN10; phase 3-6):
/// an input field or table ([ElementDescription]) or a renderer piece
/// ([PieceDescription]: a display piece the server fills, or a Group or Box
/// that holds fields).
abstract interface class FormNodeDescription {
  /// The node's code, unique within its form: the key of its evaluated state.
  String get key;

  /// The node as JSON (an element: v1; a piece: with `piece`).
  Map<String, Object?> toJson();

  /// Reads a node: a map with `action` is an [ActionDescription], one with
  /// `piece` a [PieceDescription], else an [ElementDescription] (v1).
  static FormNodeDescription fromJson(Map<String, Object?> json) => json.containsKey('action')
      ? ActionDescription.fromJson(json)
      : json.containsKey('formRef')
          ? FormRefDescription.fromJson(json)
          : json.containsKey('piece')
              ? PieceDescription.fromJson(json)
              : ElementDescription.fromJson(json);
}

/// One form inside another (renderables.md RN10, RN15.16 "3-10 built";
/// parley P33 A, P44 A, P135 A; phase 3-10): a FormRef names the embedded
/// [form], the [link] (the field of the child that points to the outer
/// record) and whether it holds one child or [many], with [min] and [max].
/// Each child is drawn as an inline copy of [embedded] (the embedded form
/// without the Input bound to the link, without Tables, FormRefs and
/// Actions: an embedded form draws its Inputs and display pieces only) and
/// saved with the outer form. Its visibility is the evaluated state of its
/// [key], like a table's.
class FormRefDescription implements FormNodeDescription {
  @override
  final String key;
  /// The word above the children; null: the code.
  final String? label;
  /// The embedded form's code.
  final String form;
  /// The field of the child's entity that points to the outer record.
  final String link;
  /// Many children ("+ Add" and a remove mark each) or one.
  final bool many;
  /// At least this many children at Save.
  final int min;
  /// At most this many children; null: no limit.
  final int? max;
  /// Off: the children are shown read-only, without "+ Add" and remove.
  final bool editable;
  /// The codes of fields whose change re-evaluates the FormRef's rule.
  final List<String> reloadOnChangeOf;
  /// The stretch factor of its layout hints.
  final int stretch;
  /// The column span of its layout hints in a GridLayout (1 by default).
  final int columnSpan;
  /// The embedded form as drawn in each child; null when the configuration
  /// has no such form (nothing is drawn then).
  final FormDescription? embedded;
  /// The word of one child: the embedded form's label, else its code ("Phone number").
  final String childLabel;

  /// Creates a FormRef description.
  const FormRefDescription({
    required this.key,
    required this.form,
    required this.link,
    this.label,
    this.many = true,
    this.min = 0,
    this.max,
    this.editable = true,
    this.reloadOnChangeOf = const [],
    this.stretch = 0,
    this.columnSpan = 1,
    this.embedded,
    String? childLabel,
  }) : childLabel = childLabel ?? form;

  /// The word above the children: the label, else the code.
  String get title => label == null || label!.trim().isEmpty ? key : label!;

  /// The upper limit drawn: [max]; one child at most with [many] off.
  int? get maxOrNull => many ? max : (max == null ? 1 : (max! < 1 ? max : 1));

  @override
  Map<String, Object?> toJson() => {
        'formRef': form,
        'key': key,
        'link': link,
        if (label != null) 'label': label,
        if (!many) 'many': false,
        if (min != 0) 'min': min,
        if (max != null) 'max': max,
        if (!editable) 'editable': false,
        if (reloadOnChangeOf.isNotEmpty) 'reloadOnChangeOf': reloadOnChangeOf,
        if (stretch != 0) 'stretch': stretch,
        if (columnSpan != 1) 'columnSpan': columnSpan,
        if (embedded != null) 'embedded': embedded!.toJson(),
        'childLabel': childLabel,
      };

  /// Reads a FormRef description.
  factory FormRefDescription.fromJson(Map<String, Object?> json) {
    final embedded = json['embedded'];
    return FormRefDescription(
      key: json['key'] as String,
      form: json['formRef'] as String,
      link: json['link'] as String? ?? '',
      label: json['label'] as String?,
      many: json['many'] as bool? ?? true,
      min: (json['min'] as num?)?.toInt() ?? 0,
      max: (json['max'] as num?)?.toInt(),
      editable: json['editable'] as bool? ?? true,
      reloadOnChangeOf: [...?(json['reloadOnChangeOf'] as List?)?.cast<String>()],
      stretch: (json['stretch'] as num?)?.toInt() ?? 0,
      columnSpan: (json['columnSpan'] as num?)?.toInt() ?? 1,
      embedded: embedded is Map ? FormDescription.fromJson(embedded.cast<String, Object?>()) : null,
      childLabel: json['childLabel'] as String?,
    );
  }
}

/// An Action (renderables.md RN2.8, RN15.16 "3-7 built"; parley P20 A,
/// P97 A; phase 3-7): one leaf for every action, drawn as a button by the
/// form view through one button path. The framework's actions of a form
/// (its actions slot, from the flags Save and Delete) and an Action stored
/// in the content are both this.
class ActionDescription implements FormNodeDescription {
  /// The action's code (`contactForm_save`, a stored Action's code).
  @override
  final String key;

  /// What it does: [save] or [delete].
  final String type;

  /// The button's word; null: the action's own.
  final String? label;

  /// `PRIMARY`, `NORMAL` or `DESTRUCTIVE`; null: the action's own.
  final String? style;

  /// True for a framework action of the actions slot (from the flags).
  final bool framework;

  /// The type of the action that saves the record.
  static const save = 'SAVE';

  /// The type of the action that deletes the record (asks first); in a
  /// table's row actions the row.
  static const delete = 'DELETE';

  /// The type of a table's action that opens its row form for a new row (phase 3-8).
  static const add = 'ADD';

  /// The type of a table's row action that opens its row form for the row (phase 3-8).
  static const edit = 'EDIT';

  /// Creates an action description.
  const ActionDescription({required this.key, required this.type, this.label, this.style, this.framework = false});

  /// The framework's Save of form [formCode] (`<form>_save`), as every form
  /// had it before phase 3-7.
  const ActionDescription.frameworkSave(String? formCode)
      : key = '${formCode}_save',
        type = save,
        label = null,
        style = 'PRIMARY',
        framework = true;

  /// The style drawn: the stored one, else the action's own.
  String get styleOrDefault => style ?? (type == delete ? 'DESTRUCTIVE' : type == save ? 'PRIMARY' : 'NORMAL');

  @override
  Map<String, Object?> toJson() => {
        'action': type,
        'key': key,
        if (label != null) 'label': label,
        if (style != null) 'style': style,
        if (framework) 'framework': true,
      };

  /// Reads an action description.
  factory ActionDescription.fromJson(Map<String, Object?> json) => ActionDescription(
        key: json['key'] as String,
        type: json['action'] as String,
        label: json['label'] as String?,
        style: json['style'] as String?,
        framework: json['framework'] as bool? ?? false,
      );
}

/// The layout of a container piece in a form (renderables.md RN4): its kind
/// (`VBoxLayout`, `HBoxLayout`, `GridLayout`, `FormLayout`) and, for a
/// grid, its number of columns.
class PieceLayoutDescription {
  /// The layout's kind.
  final String kind;
  /// GridLayout only: the number of columns (at least 1).
  final int columns;
  /// GridLayout only: the columns on a compact container (phase 3-9, P11 A;
  /// at least 1, 1 by default).
  final int columnsWhenCompact;
  /// HBoxLayout only: stays side by side on a compact container (phase 3-9,
  /// P11 A); else it stacks its children there.
  final bool keepInOneLine;
  /// GridLayout only: one weight per column (`1 : 2`, phase D3b); empty:
  /// equal widths.
  final List<int> columnWeights;

  /// Creates a layout of [kind].
  const PieceLayoutDescription(this.kind,
      {this.columns = 2, this.columnsWhenCompact = 1, this.keepInOneLine = false, this.columnWeights = const []});

  /// The layout as JSON.
  Map<String, Object?> toJson() => {
        'kind': kind,
        if (kind == 'GridLayout') 'columns': columns,
        if (kind == 'GridLayout' && columnsWhenCompact != 1) 'columnsWhenCompact': columnsWhenCompact,
        if (keepInOneLine) 'keepInOneLine': true,
        if (columnWeights.isNotEmpty) 'columnWeights': columnWeights,
      };

  /// Reads a layout; a missing one is [fallback].
  static PieceLayoutDescription fromJson(Object? json, String fallback) {
    if (json is! Map || json['kind'] is! String) return PieceLayoutDescription(fallback);
    final columns = (json['columns'] as num?)?.toInt() ?? 2;
    final compact = (json['columnsWhenCompact'] as num?)?.toInt() ?? 1;
    return PieceLayoutDescription(json['kind'] as String,
        columns: columns < 1 ? 1 : columns,
        columnsWhenCompact: compact < 1 ? 1 : compact,
        keepInOneLine: json['keepInOneLine'] == true,
        columnWeights: [
          for (final w in (json['columnWeights'] as List?) ?? const [])
            if (w is num) w.toInt() else if (w is String && int.tryParse(w.trim()) != null) int.parse(w.trim()),
        ]);
  }
}

/// A renderer piece in a form (renderables.md RN10, RN15.4; phase 3-6).
///
/// A display piece (Badge, Chip, StatusDot, Text, Field, Alert, a Group or
/// Box without fields, …) is drawn from what the evaluation fills for it
/// (`ElementState.filled`, context page), under its [hintLabel] when it
/// has one. A container ([holdsFields]: a Group whose content, or a Box
/// whose children, hold input fields or tables) is drawn by the form view:
/// its frame (a Group: [frame], [tone], [collapsible], its title filled by
/// the evaluation) and its [children] in its [layout]. Its visibility is
/// the evaluated state of its [key]; a hidden container hides its fields.
class PieceDescription implements FormNodeDescription {
  /// The piece's kind (`Badge`, `Group`, …).
  final String kind;
  @override
  final String key;
  /// The label of its layout hints, drawn above a display piece; null: none.
  final String? hintLabel;
  /// A Group's frame (`card`, `line`, `none`); null for other kinds.
  final String? frame;
  /// The colour role as configured (`WARNING`); null = neutral.
  final String? tone;
  /// A Group's fold (`no`, `open`, `closed`).
  final String collapsible;
  /// A container's layout (a Group's content slot, a Box).
  final PieceLayoutDescription layout;
  /// A container's nodes in order; empty for a display piece.
  final List<FormNodeDescription> children;
  /// The codes of fields whose change re-evaluates the piece (stored and
  /// automatic entries, RN3.4).
  final List<String> reloadOnChangeOf;
  /// Whether the piece is a container that holds fields.
  final bool holdsFields;
  /// A Tab's label (phase 3-9, FD40 A) or a Step's (phase 3-11); null: the
  /// tab or step shows its code.
  final String? label;
  /// A Wizard's summary flag (phase 3-11, P136 A): the last step starts with
  /// a read-only summary of the earlier steps; on by default.
  final bool summary;
  /// A Wizard's form after Finish (phase 3-11, P136 A): the new record opens
  /// there; null: back to where the wizard was opened.
  final String? afterFinish;
  /// The stretch factor of its layout hints (phase 3-9): its share in an
  /// HBoxLayout's width and, in a form that fills the window, of the height.
  final int stretch;
  /// The column span of its layout hints in a GridLayout (phase D3b; 1 by default).
  final int columnSpan;

  /// Creates a piece description.
  const PieceDescription({
    required this.kind,
    required this.key,
    this.hintLabel,
    this.frame,
    this.tone,
    this.collapsible = 'no',
    this.layout = const PieceLayoutDescription('VBoxLayout'),
    this.children = const [],
    this.reloadOnChangeOf = const [],
    this.holdsFields = false,
    this.label,
    this.stretch = 0,
    this.columnSpan = 1,
    this.summary = true,
    this.afterFinish,
  });

  /// The word on a Tab or a Step: its label, else its code.
  String get tabLabel => label == null || label!.trim().isEmpty ? key : label!;

  /// The input fields and tables in this piece, at any depth, in tree order.
  List<ElementDescription> get elements => [
        for (final c in children)
          if (c is ElementDescription) c else if (c is PieceDescription) ...c.elements,
      ];

  @override
  Map<String, Object?> toJson() => {
        'piece': kind,
        'key': key,
        if (hintLabel != null) 'hintLabel': hintLabel,
        if (frame != null) 'frame': frame,
        if (tone != null) 'tone': tone,
        if (collapsible != 'no') 'collapsible': collapsible,
        if (holdsFields) 'layout': layout.toJson(),
        if (children.isNotEmpty) 'children': [for (final c in children) c.toJson()],
        if (reloadOnChangeOf.isNotEmpty) 'reloadOnChangeOf': reloadOnChangeOf,
        if (holdsFields) 'holdsFields': true,
        if (label != null) 'label': label,
        if (stretch != 0) 'stretch': stretch,
        if (columnSpan != 1) 'columnSpan': columnSpan,
        if (!summary) 'summary': false,
        if (afterFinish != null) 'afterFinish': afterFinish,
      };

  /// Reads a piece description.
  factory PieceDescription.fromJson(Map<String, Object?> json) => PieceDescription(
        kind: json['piece'] as String,
        key: json['key'] as String,
        hintLabel: json['hintLabel'] as String?,
        frame: json['frame'] as String?,
        tone: json['tone'] as String?,
        collapsible: json['collapsible'] as String? ?? 'no',
        layout: PieceLayoutDescription.fromJson(json['layout'], 'VBoxLayout'),
        children: [
          for (final c in (json['children'] as List?) ?? const [])
            FormNodeDescription.fromJson((c as Map).cast<String, Object?>()),
        ],
        reloadOnChangeOf: [...?(json['reloadOnChangeOf'] as List?)?.cast<String>()],
        holdsFields: json['holdsFields'] as bool? ?? false,
        label: json['label'] as String?,
        stretch: (json['stretch'] as num?)?.toInt() ?? 0,
        columnSpan: (json['columnSpan'] as num?)?.toInt() ?? 1,
        summary: json['summary'] as bool? ?? true,
        afterFinish: json['afterFinish'] as String?,
      );
}

/// The description of one form element (widgetLibrary.md WG2 layer 2).
class ElementDescription implements FormNodeDescription {
  /// The version of the description format.
  static const int version = 1;

  /// The element's code, unique within its form.
  @override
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

  /// A table's actions slot (phase 3-8): the framework's Add from the
  /// table's flags, then stored extra Actions; null: as before 3-8 (the
  /// "+" from [allowAdd] and the callbacks). In JSON only when set.
  final List<ActionDescription>? tableActions;

  /// A table's row actions slot (phase 3-8): the framework's Edit and
  /// Delete from its flags, then stored extras; null: as before 3-8.
  final List<ActionDescription>? tableRowActions;

  /// A table's stored title slot (phase 3-8), drawn in its header instead of
  /// its code from what the evaluation filled under the slot's code.
  final PieceDescription? tableTitle;

  /// A table's stored empty slot (phase 3-8): drawn instead of "No entries."
  final PieceDescription? tableEmpty;

  /// A table's stored footer slot (phase 3-8): drawn under its rows.
  final PieceDescription? tableFooter;

  /// The stretch factor of its layout hints (phase 3-9, renderables.md RN4):
  /// its share of the width in a Box with an HBoxLayout and, for a table in a
  /// form that fills the window, of the free height; 0: none (an equal share).
  final int stretch;

  /// The column span of its layout hints in a GridLayout (phase D3b; 1 by default).
  final int columnSpan;

  /// The table's stored slots that the evaluation fills (title, empty, footer).
  List<PieceDescription> get tableSlots =>
      [if (tableTitle != null) tableTitle!, if (tableEmpty != null) tableEmpty!, if (tableFooter != null) tableFooter!];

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
    this.tableActions,
    this.tableRowActions,
    this.tableTitle,
    this.tableEmpty,
    this.tableFooter,
    this.stretch = 0,
    this.columnSpan = 1,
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
  @override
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
        if (tableActions != null) 'tableActions': [for (final a in tableActions!) a.toJson()],
        if (tableRowActions != null) 'tableRowActions': [for (final a in tableRowActions!) a.toJson()],
        if (tableTitle != null) 'tableTitle': tableTitle!.toJson(),
        if (tableEmpty != null) 'tableEmpty': tableEmpty!.toJson(),
        if (tableFooter != null) 'tableFooter': tableFooter!.toJson(),
        if (stretch != 0) 'stretch': stretch,
        if (columnSpan != 1) 'columnSpan': columnSpan,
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
      tableActions: actions(json['tableActions']),
      tableRowActions: actions(json['tableRowActions']),
      tableTitle: piece(json['tableTitle']),
      tableEmpty: piece(json['tableEmpty']),
      tableFooter: piece(json['tableFooter']),
      stretch: (json['stretch'] as num?)?.toInt() ?? 0,
      columnSpan: (json['columnSpan'] as num?)?.toInt() ?? 1,
    );
  }

  /// Reads a table's actions slot from description JSON; null when absent.
  static List<ActionDescription>? actions(Object? list) => list is List
      ? [for (final a in list) ActionDescription.fromJson((a as Map).cast<String, Object?>())]
      : null;

  /// Reads a table's slot piece from description JSON; null when absent.
  static PieceDescription? piece(Object? json) =>
      json is Map ? PieceDescription.fromJson(json.cast<String, Object?>()) : null;
}

/// The layout of a form's content slot (renderables.md RN15.5, RN15.10):
/// today always a FormLayout, which stacks the fields in a form, full width,
/// one below the other (P103 A); each input field draws its own label.
class FormLayoutDescription {
  /// The layout's kind; `FormLayout` is the only one drawn in forms so far.
  final String kind;

  /// Creates a layout description of [kind].
  const FormLayoutDescription([this.kind = formLayout]);

  /// The kind of the stacking form layout (the content slot's default).
  static const String formLayout = 'FormLayout';

  /// The layout as JSON.
  Map<String, Object?> toJson() => {'kind': kind};

  /// Reads a layout; a missing one is the FormLayout.
  factory FormLayoutDescription.fromJson(Object? json) =>
      FormLayoutDescription(json is Map && json['kind'] is String ? json['kind'] as String : formLayout);
}

/// The content slot of a form (renderables.md RN15.2): its layout and its
/// pieces in order. The pieces drawn in forms so far are input fields and
/// tables, each an [ElementDescription] (a table has the type GRID).
class FormContentDescription {
  /// The slot's code (`contactForm_content`), if known.
  final String? code;
  /// The layout that places the pieces.
  final FormLayoutDescription layout;
  /// The form's input fields and tables, in tree order, at any depth (also
  /// those inside a Group or Box).
  final List<ElementDescription> children;
  /// The slot's nodes as drawn (phase 3-6): input fields, tables and
  /// renderer pieces, a container with its own nodes. Without pieces the
  /// same as [children].
  final List<FormNodeDescription> nodes;

  /// Creates a content slot; the layout defaults to the FormLayout, the
  /// [nodes] to the [children].
  const FormContentDescription(
      {this.code, this.layout = const FormLayoutDescription(), required this.children, List<FormNodeDescription>? nodes})
      : nodes = nodes ?? children;

  /// Whether the slot holds a renderer piece or (phase 3-7) an Action (else
  /// [nodes] are the [children]).
  bool get hasPieces => nodes.any((n) => n is! ElementDescription);

  /// The slot as JSON; the nodes only when it holds a piece.
  Map<String, Object?> toJson() => {
        'code': code,
        'layout': layout.toJson(),
        'children': [for (final e in children) e.toJson()],
        if (hasPieces) 'nodes': [for (final n in nodes) n.toJson()],
      };

  /// Reads a slot.
  factory FormContentDescription.fromJson(Map<String, Object?> json) => FormContentDescription(
        code: json['code'] as String?,
        layout: FormLayoutDescription.fromJson(json['layout']),
        children: [
          for (final e in (json['children'] as List?) ?? const [])
            ElementDescription.fromJson((e as Map).cast<String, Object?>()),
        ],
        nodes: json['nodes'] is List
            ? [for (final n in json['nodes'] as List) FormNodeDescription.fromJson((n as Map).cast<String, Object?>())]
            : null,
      );
}

/// A form (WG12.3), a tree since v2 (renderables.md RN15.10): its code, its
/// entity and its content slot with the layout and the element descriptions.
class FormDescription {
  /// The version of the description format: 2, the tree. Version 1 (a flat
  /// element list) is still read ([FormDescription.fromJson]).
  static const int version = 2;

  /// The form's code.
  final String? code;
  /// The entity the form edits; null or empty for a form without one.
  final String? entityValue;
  /// The content slot: the layout and the pieces.
  final FormContentDescription content;

  /// The actions slot (phase 3-7): the framework's actions from the form's
  /// flags, in drawing order (Save, then Delete); a form without actions
  /// in its description has the one Save, as before.
  final List<ActionDescription> actions;

  /// The height setting (phase 3-9, renderables.md RN4, P12 A): [scroll]
  /// (the default, as before) or [fillWindow] (the form takes the window's
  /// height and the editor area's width; its tables share the free height).
  final String height;

  /// The title slot (0.9.0, decision REL-fixes2 A): its pieces, filled by
  /// the evaluation under the slot's code like a display piece and drawn
  /// above the content; null: no title stored (or a description without
  /// one).
  final PieceDescription? title;

  /// The default height setting: the form is as high as its content.
  static const String scroll = 'scroll';

  /// The height setting "fill window".
  static const String fillWindow = 'fillWindow';

  /// Whether the form fills the window (phase 3-9).
  bool get fillsWindow => height == fillWindow;

  /// The form's Wizard (phase 3-11, renderables.md RN15.16 "3-11 built";
  /// FD14 A: a wizard is its own form): the content's only node when it is a
  /// Wizard, else null. A Wizard beside other pieces (the server refuses it,
  /// WIZARD_NOT_ALONE) is drawn as its steps one under the other.
  PieceDescription? get wizard {
    final nodes = content.nodes;
    if (nodes.length != 1) return null;
    final only = nodes.first;
    return only is PieceDescription && only.kind == 'Wizard' ? only : null;
  }

  /// Creates a form description with the given [code] and [elements] (the
  /// v1 shape): one content slot whose FormLayout stacks the elements, and
  /// the framework's Save.
  FormDescription(this.code, {this.entityValue, required List<ElementDescription> elements})
      : content = FormContentDescription(code: code == null ? null : '${code}_content', children: elements),
        actions = [ActionDescription.frameworkSave(code)],
        height = scroll,
        title = null;

  /// Creates a form description from its tree; [actions] null: the framework's Save.
  FormDescription.tree(this.code,
      {this.entityValue, required this.content, List<ActionDescription>? actions, this.height = scroll, this.title})
      : actions = actions ?? [ActionDescription.frameworkSave(code)];

  /// The descriptions of the form's input fields and tables, in tree order
  /// (the content slot's pieces).
  List<ElementDescription> get elements => content.children;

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

  /// The description as v2 JSON (the tree).
  Map<String, Object?> toJson() => {
        'v': version,
        'code': code,
        'entityValue': entityValue,
        'content': content.toJson(),
        'actions': [for (final a in actions) a.toJson()],
        if (height != scroll) 'height': height,
        if (title != null) 'title': title!.toJson(),
      };

  /// Reads a form description: v2 (the tree) or v1 (a flat element list,
  /// read as one content slot with a FormLayout). Throws a
  /// [FormatException] on another version.
  factory FormDescription.fromJson(Map<String, Object?> json) {
    final v = json['v'];
    final code = json['code'] as String?;
    final entityValue = json['entityValue'] as String?;
    if (v == 1) {
      return FormDescription(
        code,
        entityValue: entityValue,
        elements: [
          for (final e in (json['elements'] as List?) ?? const [])
            ElementDescription.fromJson((e as Map).cast<String, Object?>()),
        ],
      );
    }
    if (v != version) throw FormatException('form description v$v, expected v1 or v$version');
    final content = json['content'];
    final actions = json['actions'];
    return FormDescription.tree(
      code,
      entityValue: entityValue,
      content: content is Map
          ? FormContentDescription.fromJson(content.cast<String, Object?>())
          : const FormContentDescription(children: []),
      actions: actions is List
          ? [for (final a in actions) ActionDescription.fromJson((a as Map).cast<String, Object?>())]
          : null,
      height: json['height'] as String? ?? scroll,
      title: json['title'] is Map ? PieceDescription.fromJson((json['title'] as Map).cast<String, Object?>()) : null,
    );
  }
}
