import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bootstrap5/flutter_bootstrap5.dart';
import '../app_config_editor/app_config_service.dart' show ElementState, EntityOption;
import '../core/action.dart' show ActionModel;
import '../core/config_forms.dart';
import '../core/description.dart';
import '../core/display.dart';
import '../core/list_source.dart';
import '../core/events.dart' show Subscription;
import '../core/form_controller.dart';
import '../core/form_data_source.dart';
import '../core/grid_placement.dart';
import '../core/list_model.dart';
import '../core/reactions.dart';
import '../core/record_model.dart';
import '../core/rendered.dart' show RenderContext, kCompactWidth;
import 'entity_form_data_source.dart';
import 'fill_column.dart';
import 'form_ref_section.dart';
import '../models/data_form_element.dart';
import '../models/editor_stack.dart';
import '../models/form_values.dart';
import '../widgets/filters/debouncer.dart';
import '../core/text.dart' as core;
import '../core/value_model.dart';
import '../widgets/fields/checkbox_field.dart';
import '../widgets/fields/checkbox_group_field.dart';
import '../widgets/fields/completion_text_field.dart';
import '../widgets/fields/date_field.dart';
import '../widgets/fields/date_range_field.dart';
import '../widgets/fields/date_time_field.dart';
import '../widgets/fields/field_format.dart';
import '../widgets/fields/field_message.dart';
import '../widgets/fields/field_model.dart';
import '../widgets/fields/locked_value.dart';
import '../widgets/fields/multi_select_field.dart';
import '../widgets/fields/number_field.dart';
import '../widgets/fields/password_field.dart';
import '../widgets/fields/radio_group_field.dart';
import '../widgets/fields/rating_field.dart';
import '../widgets/fields/searchable_select_field.dart';
import '../widgets/fields/select_field.dart';
import '../widgets/fields/slider_field.dart';
import '../widgets/fields/text_input_field.dart';
import '../widgets/fields/time_field.dart';
import '../widgets/fields/toggle_field.dart';
import '../widgets/fields/year_month_field.dart';
import '../widgets/fields/year_picker_field.dart';
import '../widgets/action_button.dart';
import '../widgets/checking_marker.dart';
import '../widgets/core_node_scope.dart';
import '../widgets/display/display_widget.dart' show labelledDisplay;
import '../widgets/rendered/rendered_view.dart';
import '../widgets/grid/form_grid.dart';
import '../widgets/test_id.dart';
import '../widgets/widget_registry.dart';
import '../theme/field_colors.dart';

/// Callback for GRID add/edit actions: pushes a child editor.
typedef GridActionCallback = void Function({
  required String targetDataFormRef,
  int? entityId,
  Map<String, dynamic> contextBindings,
  String? childLabel,
  String? sourceElementCode,
  String? parentReference,
});

/// Callback for GRID delete actions: deletes the row at once; returns null
/// on success, else the error text.
typedef GridDeleteCallback = Future<String?> Function({
  required String dataFormCode,
  required String elementCode,
  required int entityId,
});

/// Where a form is shown: an app form on its page (centred, at most 960
/// wide, "Submit", the saved record or the error under a line), or a
/// coded config form in the config editor's panel (widgetLibrary.md WG6:
/// as the hand-built panel drew it, padding 16, left-aligned, the save
/// error in red above the buttons, nothing after a save: the editor
/// shows the new tree).
enum FormLayout {
  /// An app form on its page.
  page,

  /// A coded config form in the config editor's panel.
  panel,
}

/// The form renderer (widgetLibrary.md WG2): it turns a form description
/// (layer 2) into the library's widgets (layer 1); the data comes from
/// the controller's data source (WG5.1), never from the server directly.
class FormRendererView extends StatefulWidget {
  /// The form's description (loading a DataForm gives it, WG12.3).
  final FormDescription form;
  /// The record shown; null for a new record.
  final int? entityId;
  /// Values a new record starts with (for example a parent link).
  final Map<String, dynamic>? initialValues;
  /// Called after a successful save.
  final VoidCallback? onSaved;
  /// Called before persistence with the form values and display-friendly values.
  /// Return true to proceed with normal persistence, false to skip (caller handles it).
  final Future<bool> Function(Map<String, dynamic> values, Map<String, dynamic> displayValues)? onBeforeSave;
  /// Context bindings from EditorStack: field code → resolved value.
  /// Fields present here are rendered as read-only.
  final Map<String, dynamic> contextBindings;
  /// Callback to push a child editor from a GRID add/edit action.
  final GridActionCallback? onGridAction;
  /// Callback to delete a GRID row entity.
  final GridDeleteCallback? onGridDelete;
  /// Deletes the shown record (renderables.md RN10, P97 A; phase 3-7): the
  /// form's Delete action (its flag on) asks first and then calls this, the
  /// list's delete (or the table's for a row form); null on success, else the
  /// error text, shown under the buttons. Null: the form draws no Delete
  /// (also for a new record and in the Preview).
  final Future<String?> Function()? onDelete;
  /// Called whenever a form field value changes. Used to keep EditorFrame.formState up to date.
  final void Function(Map<String, dynamic> values)? onValuesChanged;
  /// The table this form was opened from (G9): sent on save as `parent`,
  /// so the server sets the row's parent reference.
  final Map<String, dynamic>? parentLink;
  /// Pending children grouped by source element code. Used when parent has no ID.
  final Map<String, List<PendingChild>> pendingChildrenByElement;
  /// Callback to remove a pending child by element code and index.
  final void Function(String elementCode, int index)? onRemovePending;
  /// Called once with the values the form starts with (after defaults are
  /// filled in); "unsaved changes" compares the current values with these.
  final void Function(Map<String, dynamic> values)? onBaselineReady;
  /// The elements the user changed (FB2, `dataForms.md` DF1.2): a new
  /// record sends only these and its context bindings, so an untouched
  /// field keeps the entity's default. Owned by the caller (the editor
  /// frame) so it outlives this widget when the form is rebuilt; null =
  /// the form keeps its own.
  final Set<String>? touched;
  /// The form's state (widgetLibrary.md WG4.4, WG4.5): values, start
  /// values, touched set, messages, sequence numbers, pending rows. Owned
  /// by the caller (the editor stack's frame), so it survives this widget;
  /// the caller disposes it. Null: the form makes its own on an
  /// [EntityFormDataSource] from the parameters above and disposes it with
  /// itself (forms outside the stack).
  final FormController? controller;

  /// Page or config panel (see [FormLayout]).
  final FormLayout layout;

  /// The save button's word; null: "Submit".
  final String? saveLabel;

  /// Drawn above the fields (the config panel's node type).
  final Widget? header;

  /// Drawn after the save button in its row (the config panel's Copy and
  /// Delete).
  final List<Widget> extraActions;

  /// An error of the caller's own actions (the config panel's Copy and
  /// Delete), shown where a save error shows.
  final String? errorText;

  /// The designer's Preview (formDesigner.md DS3.5; phase D1b): read-only,
  /// inputs inert, no Save, tables without add, edit or delete (give no
  /// grid callbacks); a hidden piece is drawn dimmed with a crossed-out eye
  /// unless [previewAsUser] ("as the user sees it": it is left out).
  final bool preview;

  /// In [preview]: leave hidden pieces out, as the user sees the form.
  final bool previewAsUser;

  /// The open tab of each Tabs by its key, kept by the caller across
  /// rebuilds (the designer's Preview, formDesigner.md DS3.11; phase D3b);
  /// null: the view keeps its own.
  final Map<String, String>? openTabs;

  /// A tab was opened: Tabs [tabsKey], Tab [tabKey] (the designer follows).
  final void Function(String tabsKey, String tabKey)? onTabChanged;

  /// A child of a FormRef (renderables.md RN15.16 "3-10 built"; phase 3-10):
  /// only the content is drawn (no scroll view, actions, message or
  /// checking marker); the outer form validates, checks and saves it
  /// through [embeddedHooks].
  final bool embedded;

  /// Filled by an [embedded] view: how the outer form validates and checks it.
  final EmbeddedFormHooks? embeddedHooks;

  /// The scope of the test ids (`field.<scope>.<element>`, `form.<scope>…`);
  /// null: the form's code. A FormRef's child n uses `<form>.<ref>.<n>`.
  final String? testScope;

  /// Every field read-only (a FormRef that is not editable, a removed child).
  final bool readOnly;

  /// A wizard's Cancel (phase 3-11, P136 A): called after the form asked
  /// (once a field changed); the caller closes the wizard. Nothing is saved.
  final VoidCallback? onCancel;

  /// A wizard's Finish saved the new record (phase 3-11, P136 A): its id and
  /// the Wizard's form after Finish (null: back to the opener). Null: a
  /// wizard calls [onSaved] as any form.
  final void Function(int entityId, String? afterFinish)? onFinished;

  /// Creates the renderer of [form]; the record [entityId] or a new one.
  const FormRendererView({
    super.key,
    required this.form,
    this.entityId,
    this.initialValues,
    this.onSaved,
    this.onBeforeSave,
    this.contextBindings = const {},
    this.onGridAction,
    this.onGridDelete,
    this.onDelete,
    this.onValuesChanged,
    this.pendingChildrenByElement = const {},
    this.parentLink,
    this.onRemovePending,
    this.onBaselineReady,
    this.touched,
    this.controller,
    this.layout = FormLayout.page,
    this.saveLabel,
    this.header,
    this.extraActions = const [],
    this.errorText,
    this.preview = false,
    this.previewAsUser = false,
    this.openTabs,
    this.onTabChanged,
    this.embedded = false,
    this.embeddedHooks,
    this.testScope,
    this.readOnly = false,
    this.onCancel,
    this.onFinished,
  });

  @override
  State<FormRendererView> createState() => _FormRendererViewState();
}

class _FormRendererViewState extends State<FormRendererView> {
  final _formKey = GlobalKey<FormState>();

  // ── The form's state lives in the controller (widgetLibrary.md WG4.4,
  // WG4.5): values, start values, touched set, messages and which are
  // shown, the check and evaluation sequence numbers, the evaluation
  // answers, "first evaluation done", pending rows. Focus, typing and
  // what only this screen draws stay here.
  late final FormController _controller;
  /// The controller this widget made itself (no [FormRendererView.controller]);
  /// disposed with the widget.
  FormController? _ownController;
  /// This widget's view of the controller ([FormController.beginView]).
  late final int _view;
  late final FormDataSource _data;

  /// The current values (a live view of the record model).
  Map<String, dynamic> get _values => _controller.record.valuesView;
  /// The evaluation answer of element [key] (ElementState, E3.5).
  ElementState? _elementState(String key) => _controller.evaluation(key)?.detail as ElementState?;
  /// True once the first evaluation answered (or failed): until then entity
  /// selects wait for their (possibly filtered) options instead of loading
  /// the unfiltered list themselves.
  bool get _initialEvaluationDone => _controller.firstEvaluationDone;

  final Map<String, String> _displayLabels = {}; // entity select labels for display
  /// Redraws one element (budget WG9.4): a keystroke redraws only the
  /// changed field, not the form.
  final Map<String, _Redraw> _redraws = {};
  /// Each element's own form around its widget: a field's change
  /// rebuilds only that element's form, not every field of the page
  /// (Flutter rebuilds all fields of a form on each change). Save
  /// validates and saves them with the page's form.
  final Map<String, GlobalKey<FormState>> _elementForms = {};
  /// The element's own field of the page's form (mandatory, VR7.3).
  final Map<String, GlobalKey<FormFieldState<Object?>>> _elementFields = {};
  /// Event subscriptions and command handlers of this view (WG11.2):
  /// cancelled in dispose.
  final List<Subscription> _subscriptions = [];
  final Map<String, int> _reloadCounters = {}; // per-element reload counter for forcing rebuilds
  String? _submitResult;

  // ── Validity (FC1, `validity.md` VR7) ──────────────────────────────
  // Messages and which of them may show are the controller's.
  /// Elements typed in since they last lost the focus: their own message
  /// is hidden until the focus leaves the element.
  final Set<String> _typing = {};
  /// The values the last check was sent with ("changed since last check").
  Map<String, dynamic> _checkedValues = {};
  bool _saving = false;
  /// The action models of the form's buttons by the Action's code (one per
  /// Action, kept while the form lives: a button keeps its running state).
  final Map<String, ActionModel> _actionModels = {};
  /// One focus node per element, around the whole element (its text and
  /// its own buttons): the element is left when this node loses the focus.
  final Map<String, FocusNode> _elementFocus = {};
  /// ▲▼ of a year picker: the check runs 300 ms after the last click, not
  /// on each click (VR7.1, CW51A R3-10).
  final Debouncer _stepCheck = Debouncer();

  /// Picked values: checked on change. Text-like elements (text, number,
  /// e-mail, password, long text, date, time, year–month, a typed year)
  /// are checked on leaving; the slider on let-go; the year picker's grid
  /// at once and its ▲▼ 300 ms after the last click (VR7.1).
  static const _checkedOnChange = {
    DataFormElementType.select,
    DataFormElementType.multiSelect,
    DataFormElementType.checkboxGroup,
    DataFormElementType.radioGroup,
    DataFormElementType.checkbox,
    DataFormElementType.toggle,
    DataFormElementType.rating,
    DataFormElementType.entitySelect,
  };

  /// Values of the elements the form may write (see
  /// [ElementDescription.isWritable]); only these are saved and reported.
  Map<String, dynamic> get _writableValues => _controller.writableValues;

  /// The elements the user changed (see [FormRendererView.touched]).
  Set<String> get _touched => _controller.record.touched;

  /// The values the check and the save send: of a stored record every
  /// writable value; of a new record only the touched and the bound ones
  /// (FB2, `dataForms.md` DF1.2): an untouched field keeps the entity's
  /// default on the server.
  Map<String, dynamic> get _valuesToSend => valuesToSend(
        _writableValues,
        isNew: widget.entityId == null,
        sentKeys: {..._touched, ...widget.contextBindings.keys},
      );

  /// [how]: a value changed by a button of the field itself (the year
  /// picker's grid or ▲▼) rather than by typing; null = by the element's
  /// type (picked values at once, typed ones on leaving).
  ///
  /// The steps keep their order: the record model takes the value, the
  /// check of a picked value starts (with the values before any reload),
  /// then `ValueChanged` climbs the event tree (WG11.2), where the
  /// configured reaction `reloadOnChangeOf` ([ReloadOnChangeOf], attached
  /// in initState) empties the writable dependents and evaluates; then the
  /// field redraws (only it, budget WG9.4) and the values are reported.
  void _updateValue(String key, dynamic value, {ChangedBy? how}) {
    // Empty text is no value (bug-fix plan B2).
    if (value is String && value.trim().isEmpty) value = null;
    // The record model takes it, marks it touched, lets its message show
    final old = _values[key];
    _controller.setValue(key, value, emit: false);
    final element = widget.form.elements.where((e) => e.key == key).firstOrNull;
    if (how == ChangedBy.pick) {
      _typing.remove(key); // a picked year counts like a picked value
      _check();
    } else if (how == ChangedBy.step) {
      _stepCheck.run(() {
        if (!mounted) return;
        _typing.remove(key);
        _check();
      });
    } else if (element != null && _checkedOnChange.contains(element.type)) {
      _check();
    } else if (element != null && element.type != DataFormElementType.slider) {
      _typing.add(key); // typing hides the field's own message
    }
    // The event climbs element → form → frame → app; reloadOnChangeOf
    // reacts on the form's node.
    _controller.valueChanged(key, oldValue: old, newValue: value);
    _redraw(key);
    widget.onValuesChanged?.call(_writableValues);
  }

  /// Redraws element [key] only.
  void _redraw(String key) => _redraws[key]?.redraw();

  /// Runs the evaluation (E3.5) through the controller, which numbers
  /// every call like the check: an answer covers only the elements
  /// affected by its change, so an older answer is still applied, but
  /// never to an element a newer answer has already set (LB2). Read-only
  /// (dotted) elements get their value from it. Evaluation errors leave
  /// the form usable; entity selects then load their options themselves.
  Future<void> _evaluateForm({String? changedElement}) async {
    if (widget.form.code == null) return;
    final applied = await _controller.evaluate(changedElement: changedElement);
    if (!mounted || applied == null) return;
    setState(() {
      // Bump reload counters for elements whose options or value changed
      for (final key in applied) {
        final state = _elementState(key);
        if (state != null && (state.options != null || state.hasValue)) {
          _reloadCounters[key] = (_reloadCounters[key] ?? 0) + 1;
        }
      }
    });
  }

  /// Runs the check call (VR3.3) with the values the form sends. The
  /// controller numbers every call; an answer that is not the latest is
  /// not shown. Returns the messages (also of an older call, for Save),
  /// or null when the call failed: then nothing is blocked (the server
  /// checks on Save anyway). [showAll]: show the messages of every
  /// element (opening, Save).
  Future<Map<String, String>?> _check({bool showAll = false}) async {
    if (widget.form.code == null || !widget.form.hasEntity) return null;
    _stepCheck.cancel(); // this check covers the latest ▲▼ clicks too
    final seq = _controller.checkSequence + 1;
    _checkedValues = Map<String, dynamic>.of(_values);
    final results = await _controller.check(showAll: showAll, values: _valuesToSend);
    if (results != null && mounted && seq == _controller.checkSequence && showAll) {
      setState(() => _typing.clear());
    }
    return results;
  }

  /// The controller's state changed (an answer arrived): draw it.
  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  /// The focus left element [e]: check it if its value changed since the
  /// last check; show its message again (typing had hidden it).
  void _onElementFocusChange(ElementDescription e, bool hasFocus) {
    if (hasFocus) return;
    final wasTyping = _typing.remove(e.key);
    if (!formValueEqual(_values[e.key], _checkedValues[e.key])) {
      _check();
    } else if (wasTyping && mounted) {
      setState(() {});
    }
  }

  /// The message shown under [e], or null: its check message, else a
  /// note of its evaluation (a config form's stored problem, WG5.1).
  String? _messageFor(ElementDescription e) {
    if (_typing.contains(e.key)) return null;
    return _controller.shownMessage(e.key) ?? _controller.evaluation(e.key)?.message;
  }

  /// The form a GRID's rows open in (its dataFormRef, G9.6).
  String? _rowForm(ElementDescription e) => e.dataFormRef;

  /// The title of that form for "+" and breadcrumbs.
  String? _rowFormTitle(ElementDescription e) => e.rowFormLabel;

  /// A locked select as text (F8): the record's text from the evaluation,
  /// no option list. Empty while the evaluation runs and when there is no
  /// value; marked when the record does not exist.
  Widget _lockedSelectText(ElementDescription e) {
    final state = _elementState(e.key);
    final missing = state?.missing ?? false;
    final text = missing ? '(record ${_values[e.key]} not found)' : (state?.label ?? '');
    return Padding(
      padding: EdgeInsets.zero,
      child: LockedValue(
          label: core.Text.literal(e.label),
          text: text,
          missing: missing,
          testIdBase: 'field.$_scope.${e.key}'),
    );
  }

  @override
  void initState() {
    super.initState();
    final given = widget.controller;
    if (given != null) {
      _controller = given;
      // App forms: an EntityFormDataSource; a coded config form: a
      // ConfigNodeDataSource (WG5.1)
      _data = given.data;
    } else {
      // A form outside the editor stack (widgetLibrary.md WG4.5): its own
      // controller on today's calls, reading this widget's parameters.
      _data = EntityFormDataSource(
        description: () => widget.form,
        contextBindings: () => widget.contextBindings,
        parentLink: () => widget.parentLink,
        pendingRows: () => [for (final l in widget.pendingChildrenByElement.values) ...l],
      );
      // Its pending rows are the ones passed in (the grid reads them from
      // the controller's list model, widgetLibrary.md WG4.4).
      _controller = _ownController = FormController(
          data: _data,
          entityId: widget.entityId,
          touched: widget.touched,
          pending: ListModel<RecordModel>(items: _pendingGiven()));
    }
    _controller.entityId = widget.entityId;
    // A form outside the stack hangs its controller under the nearest
    // core node (the app's); a frame's controller hangs under its frame.
    _ownController?.parent = CoreNodeScope.maybeOf(context);
    _controller.writableKeys = [for (final e in widget.form.elements) if (e.isWritable) e.key];
    _attachReactions();
    // Messages, evaluations and "first evaluation done" start anew with
    // each form shown; values, start values and touched stay (WG4.5).
    _view = _controller.beginView();
    _controller.addListener(_onControllerChanged);
    // a FormRef's child (phase 3-10): the outer form validates and checks it
    final hooks = widget.embeddedHooks;
    if (hooks != null) {
      hooks.validate = _validate;
      hooks.check = () => _check(showAll: true);
    }
    // the children of this form's FormRefs go with its check and save
    final data = _data;
    if (_formRefs.isNotEmpty && data is EntityFormDataSource) data.embeddedRows = _formRefEntries;
    final initial = widget.initialValues;
    final values = <String, dynamic>{};
    for (final e in widget.form.elements) {
      // Context-bound fields get their value from the binding, overriding initial
      if (widget.contextBindings.containsKey(e.key)) {
        values[e.key] = widget.contextBindings[e.key];
      } else if (initial != null && initial.containsKey(e.key)) {
        values[e.key] = initial[e.key];
      } else {
        // A new record's values come from the entity's defaults
        // (initialValues, FB2 `dataForms.md` DF1.1); a field without one is
        // empty: a checkbox or toggle shows unticked, a slider its minimum,
        // a rating no star, and they stay empty until touched (DF1.2).
        values[e.key] = switch (e.type) {
          DataFormElementType.checkboxGroup ||
          DataFormElementType.multiSelect =>
            <String>[],
          _ => null,
        };
      }
    }
    _controller.record.replaceValues(values);
    // The start values are set once per controller: a form built again
    // after a row's form keeps the first ones.
    _controller.startOnce(_writableValues);
    widget.onBaselineReady?.call(_writableValues);
    _checkedValues = Map<String, dynamic>.of(_values);
    // Initial evaluation: determine visibility and options for all elements.
    // Deferred to after first frame to avoid setState during build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _evaluateForm();
      // A stored record is checked once on opening, and its messages show
      // (VR7.1); a new record is not.
      if (widget.entityId != null) _check(showAll: true);
    });
  }

  /// The widget is reused with new parameters (same place, no new key):
  /// what was read from the widget on each call before is kept current.
  @override
  void didUpdateWidget(FormRendererView oldWidget) {
    super.didUpdateWidget(oldWidget);
    assert(identical(oldWidget.controller, widget.controller),
        'a new controller needs a new form widget (key)');
    _controller.entityId = widget.entityId;
    _controller.writableKeys = [for (final e in widget.form.elements) if (e.isWritable) e.key];
    if (_ownController != null &&
        !identical(oldWidget.pendingChildrenByElement, widget.pendingChildrenByElement)) {
      _ownController!.pending.setItems(_pendingGiven());
    }
  }

  /// The configured reactions of this form (WG11.4) on the event tree:
  /// `reloadOnChangeOf`; an element it reloads drops its shown label and
  /// redraws on the command "reload".
  void _attachReactions() {
    _subscriptions.add(ReloadOnChangeOf.attach(_controller, widget.form.elements,
        evaluate: (changed) => _evaluateForm(changedElement: changed),
        pieces: [
          ..._pieces(widget.form.content.nodes),
          for (final e in widget.form.elements) ...e.tableSlots,
          if (widget.form.title != null) widget.form.title!,
          // a FormRef's rule is re-evaluated like a piece's (phase 3-10)
          for (final r in _formRefsOf(widget.form.content.nodes))
            PieceDescription(kind: 'FormRef', key: r.key, reloadOnChangeOf: r.reloadOnChangeOf),
        ]));
    for (final e in widget.form.elements) {
      if (e.reloadOnChangeOf.isEmpty) continue;
      _subscriptions.add(_controller.element(e.key).onCommand('reload', (_) {
        _displayLabels.remove(e.key);
        _redraw(e.key);
      }));
    }
  }

  /// The pending rows passed in, table by table.
  List<RecordModel> _pendingGiven() =>
      [for (final l in widget.pendingChildrenByElement.values) ...l];

  @override
  void dispose() {
    for (final n in _elementFocus.values) {
      n.dispose();
    }
    _stepCheck.dispose();
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    for (final r in _redraws.values) {
      r.dispose();
    }
    // Answers of calls this form started are dropped from now on (WG4.5)
    _controller.removeListener(_onControllerChanged);
    final hooks = widget.embeddedHooks;
    if (hooks != null && hooks.validate == _validate) {
      hooks.validate = null;
      hooks.check = null;
    }
    _controller.endView(_view);
    _ownController?.dispose();
    super.dispose();
  }

  /// Save (VR7.3): mandatory fields and value formats in the form, then a
  /// fresh check of every rule, then the save. A message blocks it; a
  /// failed check call does not (the server checks again).
  Future<void> _onSubmit() async {
    if (_saving) return;
    var valid = _validate();
    // the children of the shown FormRefs and their limits (phase 3-10, P135 A)
    final refs = [for (final r in _formRefs) if (_isFormRefShown(r)) _formRefModel(r)];
    final lines = <String>[];
    for (final m in refs) {
      if (!m.validate()) {
        valid = false;
        // the limits, else a child's own message (shown in its card): named under Save (P135 A)
        lines.add('${m.ref.title}: ${m.limitMessage ?? 'an entry has a message'}');
      }
    }
    setState(() {
      _typing.clear();
      _controller.showMessages();
      // a tab that holds an error opens (phase 3-9, P134 A)
      if (!valid) _openErrorTabs();
      // a wizard opens the first step that holds an error (phase 3-11, P136 A)
      if (!valid) _openErrorStep();
      _submitResult = lines.isEmpty ? _submitResult : 'Not saved:\n${lines.join('\n')}';
    });
    if (!valid) {
      // a wizard's Finish (phase 3-11): the server's rules are checked as
      // well, so their messages are marked in the steps too (one check of
      // the form's "checking" marker)
      if (_wizard != null && widget.form.hasEntity && !_saving) {
        _saving = true;
        try {
          await _controller.track(() => _check(showAll: true));
          if (mounted) setState(_openErrorStep);
        } finally {
          _saving = false;
        }
      }
      return;
    }
    _formKey.currentState!.save();
    for (final k in _elementForms.values) {
      k.currentState?.save();
    }
    if (!widget.form.hasEntity) {
      _showValues();
      return;
    }
    _saving = true;
    try {
      // The check and the save count as one call for the "checking"
      // marker (WG10.5): it stays on from the check to the save's answer.
      await _controller.track(() async {
        final results = await Future.wait([
          _check(showAll: true),
          for (final m in refs) m.check().then<Map<String, String>?>((ok) => ok ? const {} : null),
        ]);
        if (!mounted) return;
        final messages = results.first;
        // a child with a message (shown in its card): named under Save (phase 3-10)
        final childBlocked = [
          for (var i = 0; i < refs.length; i++)
            if (results[i + 1] == null) refs[i].ref.title,
        ];
        if ((messages != null && messages.isNotEmpty) || childBlocked.isNotEmpty) {
          // Messages of elements the page does not show (hidden) go below
          // the button, so a blocked Save always says why (VE2.3).
          final shownKeys = {for (final e in widget.form.elements) if (_isElementVisible(e)) e.key};
          final elsewhere = (messages ?? const <String, String>{}).entries.where((m) => !shownKeys.contains(m.key)).toList();
          _openErrorTabs();
          _openErrorStep();
          setState(() => _submitResult = elsewhere.isEmpty && childBlocked.isEmpty
              ? null
              : 'Not saved:\n${[
                  ...elsewhere.map((m) => "${m.key}: ${m.value}"),
                  ...childBlocked.map((t) => '$t: an entry has a message'),
                ].join('\n')}');
          return;
        }
        await _persistEntity();
      });
    } finally {
      _saving = false;
    }
  }

  /// Validates the page's form and each element's own form, as one form
  /// did: every field is validated; the first message in form order is
  /// announced to screen readers (the forms themselves announce nothing,
  /// see [_NoAnnounce]).
  bool _validate() {
    var valid = _formKey.currentState!.validate();
    for (final e in widget.form.elements) {
      final form = _elementForms[e.key]?.currentState;
      if (form != null && !form.validate()) valid = false;
    }
    if (!valid) _announceFirstMessage();
    return valid;
  }

  void _announceFirstMessage() {
    String? first;
    for (final e in widget.form.elements) {
      final own = _elementFields[e.key]?.currentState?.errorText;
      if (own != null && own.isNotEmpty) {
        first = own;
        break;
      }
      final inner = _elementForms[e.key]?.currentContext;
      if (inner != null) first = _firstFieldMessage(inner);
      if (first != null) break;
    }
    if (first == null || !(MediaQuery.maybeSupportsAnnounceOf(context) ?? false)) return;
    final view = View.of(context);
    final direction = Directionality.of(context);
    void announce() => SemanticsService.sendAnnouncement(view, first!, direction,
        assertiveness: Assertiveness.assertive);
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      // as Flutter's form does: VoiceOver needs a moment
      unawaited(Future<void>.delayed(const Duration(seconds: 1), announce));
    } else {
      announce();
    }
  }

  /// The first message of a form field below [context], or null.
  static String? _firstFieldMessage(BuildContext context) {
    String? found;
    void visit(Element el) {
      if (found != null) return;
      if (el is StatefulElement && el.state is FormFieldState) {
        final text = (el.state as FormFieldState).errorText;
        if (text != null && text.isNotEmpty) {
          found = text;
          return;
        }
      }
      el.visitChildElements(visit);
    }
    context.visitChildElements(visit);
    return found;
  }

  void _showValues() {
    setState(() {
      _submitResult = _values.entries.map((e) {
        final v = e.value;
        if (v == null) return '${e.key}: -';
        if (v is List) return '${e.key}: ${v.isEmpty ? '-' : v.join(', ')}';
        if (v is double) return '${e.key}: ${v.toStringAsFixed(1)}';
        return '${e.key}: $v';
      }).join('\n');
    });
  }

  Future<void> _persistEntity() async {
    // Only the writable elements of this form are sent: never read-only
    // (dotted) fields, grids or values of other forms.
    final filteredValues = _writableValues;

    // Check if caller wants to intercept (e.g., collect as pending instead of persisting)
    if (widget.onBeforeSave != null) {
      final shouldPersist = await widget.onBeforeSave!(filteredValues, Map<String, String>.from(_displayLabels));
      if (!shouldPersist) return; // Caller handled it
    }

    try {
      final saved = await _data.save(_valuesToSend, entityId: widget.entityId);
      // The form was closed meanwhile: the answer is dropped (WG4.5)
      if (!mounted) return;
      if (widget.layout == FormLayout.panel) {
        // The config panel shows nothing after a save: the editor gets
        // the new tree (and with it a new panel)
        if (_submitResult != null) setState(() => _submitResult = null);
        widget.onSaved?.call();
        return;
      }
      final entityId = saved['entityId'];
      // a wizard's Finish (phase 3-11, P136 A): the caller opens the new
      // record in the form after Finish, or goes back
      final finished = widget.onFinished;
      final id = entityId is num ? entityId.toInt() : int.tryParse('$entityId');
      if (_wizard != null && finished != null && id != null) {
        finished(id, _wizard!.afterFinish);
        return;
      }
      setState(() {
        _submitResult = 'Saved entity (id=$entityId)\n'
            '${filteredValues.entries.map((e) => '${e.key}: ${e.value ?? '-'}').join('\n')}';
      });
      widget.onSaved?.call();
    } on FormSaveRefused catch (refused) {
      if (!mounted) return;
      setState(() => _submitResult = refused.toString());
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitResult = widget.layout == FormLayout.panel ? '$e' : 'Error: $e');
    }
  }

  /// May the user edit [e] now? [ElementDescription.isWritable], and for an
  /// element with an editability rule the rule's result for this record
  /// (locked until the evaluation answers).
  /// A second piece on the same value is drawn read-only for this record
  /// (one field, one writer: formDesigner.md DS4.20, FD65 A; the server's
  /// evaluation names the writer, recomputed whenever visibility changes).
  bool _canEdit(ElementDescription e) {
    if (widget.readOnly || !e.isWritable) return false;
    if (_writtenBy(e) != null) return false;
    if (e.editabilityExpressionRef == null) return true;
    return _elementState(e.key)?.editable ?? false;
  }

  /// The piece that writes [e]'s value for this record; null: [e] itself.
  String? _writtenBy(ElementDescription e) => _elementState(e.key)?.writtenBy;

  bool _isElementVisible(ElementDescription e) {
    if (!_containersVisible(e.key)) return false;
    final state = _elementState(e.key);
    if (state == null) return true; // no state = visible by default
    return state.visible;
  }

  /// Is the piece or container [key] visible by its own evaluated state?
  bool _isKeyVisible(String key) => _elementState(key)?.visible ?? true;

  /// The scope of this view's test ids: [FormRendererView.testScope], else the form's code.
  String get _scope => widget.testScope ?? widget.form.code ?? '';

  /// The FormRefs of [nodes] at any depth (phase 3-10).
  static List<FormRefDescription> _formRefsOf(List<FormNodeDescription> nodes) => [
        for (final n in nodes)
          if (n is FormRefDescription) n else if (n is PieceDescription) ..._formRefsOf(n.children),
      ];

  /// This form's FormRefs.
  late final List<FormRefDescription> _formRefs = _formRefsOf(widget.form.content.nodes);

  /// The model of FormRef [r], kept by the controller (it outlives this widget).
  FormRefModel _formRefModel(FormRefDescription r) {
    final existing = _controller.embedded[r.key];
    if (existing is FormRefModel) {
      existing.ref = r;
      return existing;
    }
    final model = FormRefModel(ref: r, formCode: widget.form.code ?? '');
    _controller.embedded[r.key] = model;
    return model;
  }

  /// Is FormRef [r] shown: its rule and those of the containers around it (phase 3-10)?
  bool _isFormRefShown(FormRefDescription r) =>
      (_isKeyVisible(r.key) && _containersVisible(r.key)) || (widget.preview && !widget.previewAsUser);

  /// The pending entries of the shown FormRefs, sent with the check and the
  /// save; a hidden FormRef sends nothing (its children stay untouched).
  List<Map<String, dynamic>> _formRefEntries() => [
        for (final r in _formRefs)
          if (_isFormRefShown(r)) ..._formRefModel(r).entries(),
      ];

  /// The renderer pieces of [nodes] at any depth (phase 3-6).
  static List<PieceDescription> _pieces(List<FormNodeDescription> nodes) => [
        for (final n in nodes)
          if (n is PieceDescription) ...[n, ..._pieces(n.children)],
      ];

  /// Field key → the keys of the containers it sits in (phase 3-6).
  late final Map<String, List<String>> _containers = () {
    final map = <String, List<String>>{};
    void walk(List<FormNodeDescription> nodes, List<String> around) {
      for (final n in nodes) {
        if (n is ElementDescription || n is FormRefDescription) {
          if (around.isNotEmpty) map[n.key] = around;
        } else if (n is PieceDescription && n.holdsFields) {
          walk(n.children, [...around, n.key]);
        }
      }
    }

    walk(widget.form.content.nodes, const []);
    return map;
  }();

  /// Are all containers around field [key] visible? A hidden container
  /// hides its fields (and the server saves them empty).
  bool _containersVisible(String key) => (_containers[key] ?? const []).every(_isKeyVisible);

  /// The form's tree (renderables.md RN15.10, phase 3-4): Form → content
  /// slot → its layout → the input fields and tables. A FormLayout stacks
  /// the fields in a form, full width, one below the other, each drawing
  /// its own label (P103 A): the rows of [_buildRows]. A layout this
  /// library does not draw in forms yet is drawn as a FormLayout.
  List<Widget> _buildContent(FormContentDescription content) {
    switch (content.layout.kind) {
      case FormLayoutDescription.formLayout:
      default:
        return _buildNodes(content.nodes);
    }
  }

  /// The stacked rows of [nodes] (phase 3-6): runs of fields as
  /// [_buildRows], each renderer piece a row of its own, full width.
  List<Widget> _buildNodes(List<FormNodeDescription> nodes) {
    final out = <Widget>[];
    var run = <ElementDescription>[];
    void flush() {
      if (run.isNotEmpty) out.addAll(_buildRows(run));
      run = [];
    }

    for (final n in nodes) {
      if (n is ElementDescription) {
        run.add(n);
      } else if (n is ActionDescription) {
        // an Action stored in the content (phase 3-7): a row with its button, as the actions row draws it
        flush();
        final button = _buildAction(n);
        if (button == null) continue;
        out.add(KeyedSubtree(
            key: ValueKey('row.${n.key}'),
            child: Padding(padding: const EdgeInsets.only(bottom: 8), child: Align(alignment: Alignment.centerLeft, child: button))));
      } else if (n is FormRefDescription) {
        // one form inside another (phase 3-10): its children as cards
        flush();
        if (!_isFormRefShown(n)) continue;
        final section = testId('field.$_scope.${n.key}', Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: FormRefSection(
            key: ValueKey('formRef.${n.key}'),
            model: _formRefModel(n),
            outer: _data,
            outerId: widget.entityId,
            scope: _scope,
            preview: widget.preview,
          ),
        ));
        out.add(KeyedSubtree(key: ValueKey('row.${n.key}'), child: section));
      } else if (n is PieceDescription) {
        flush();
        if (!_isPieceShown(n)) continue;
        out.add(widget.layout == FormLayout.panel
            ? KeyedSubtree(key: ValueKey('row.${n.key}'), child: _buildPiece(n))
            : KeyedSubtree(
                key: ValueKey('row.${n.key}'),
                child: FB5Row(classNames: 'g-3', children: [
                  FB5Col(key: ValueKey('col.${n.key}'), classNames: 'col-12', child: _buildPiece(n)),
                ])));
      }
    }
    flush();
    return out;
  }

  /// Drawn: visible, or hidden in the Preview while it shows hidden pieces dimmed.
  bool _isPieceShown(PieceDescription p) => _isKeyVisible(p.key) || (widget.preview && !widget.previewAsUser);

  /// One renderer piece (renderables.md RN10; phase 3-6): a container with
  /// its frame and nodes, else a display piece drawn from what the
  /// evaluation filled for it (context page) under its hint label. In the
  /// Preview inert (the fields inside a container stay as in the Preview),
  /// a hidden piece dimmed with a crossed-out eye, as a field.
  Widget _buildPiece(PieceDescription p) {
    final id = 'field.$_scope.${p.key}';
    // a display piece keeps the message place under it, as every field and
    // the display elements before (the same gaps, VR7.2)
    Widget piece = p.holdsFields
        ? _buildContainer(p)
        : FieldMessage(testIdBase: id, message: null, child: _buildDisplayPiece(p));
    if (widget.preview && !p.holdsFields) piece = ExcludeFocus(child: IgnorePointer(child: piece));
    piece = testId(id, piece);
    if (!widget.preview || _isKeyVisible(p.key)) return piece;
    return testId(
      '$id.hidden',
      Stack(children: [
        Opacity(opacity: 0.4, child: piece),
        const Positioned(
          right: 0,
          top: 0,
          child: Tooltip(
            message: 'hidden for this record (its visibility rule)',
            child: Icon(Icons.visibility_off, size: 16),
          ),
        ),
      ]),
    );
  }

  /// A display piece: the evaluation's render (nothing before it answers),
  /// under the hint label like a display element before (a leaf keeps its
  /// label when its value is empty).
  Widget _buildDisplayPiece(PieceDescription p) {
    final filled = _elementState(p.key)?.filled;
    final drawn = filled == null
        ? const SizedBox.shrink()
        : RenderedView.fromJson(filled, context: RenderContext.page, adaptive: true);
    return Builder(builder: (context) => labelledDisplay(context, p.hintLabel, drawn));
  }

  /// A container that holds fields: a Group's frame (its title filled by
  /// the evaluation) or a Box, the nodes in its layout.
  Widget _buildContainer(PieceDescription p, {bool fill = false}) {
    if (p.kind == 'Tabs') return _buildTabs(p, fill: fill);
    final content = _layoutNodes(p);
    if (p.kind != 'Group') return content;
    final title = _elementState(p.key)?.filled;
    return RenderedGroupFrame(
      frame: p.frame ?? 'card',
      tone: p.tone,
      collapsible: p.collapsible,
      title: title == null ? null : RenderedView.fromJson(title, context: RenderContext.page),
      content: content,
    );
  }

  /// The nodes of container [p] in its layout: a VBox or FormLayout stacks
  /// them (the form's rows), an HBox puts them side by side, each taking a
  /// share of the width by its stretch hint (an equal share without one), a
  /// GridLayout in rows of its columns. The width class comes from the
  /// container's own width (phase 3-9, renderables.md RN4, P11 A, P22 A):
  /// below [kCompactWidth] an HBox stacks its nodes unless it keeps them in
  /// one line, and a GridLayout uses its columns when compact.
  Widget _layoutNodes(PieceDescription p) {
    final layout = p.layout;
    if (layout.kind != 'HBoxLayout' && layout.kind != 'GridLayout') {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _buildNodes(p.children));
    }
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.hasBoundedWidth && constraints.maxWidth < kCompactWidth;
      final hbox = layout.kind == 'HBoxLayout';
      if (compact && hbox && !layout.keepInOneLine) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _buildNodes(p.children));
      }
      if (hbox) {
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var j = 0; j < p.children.length; j++) _cell(p.children[j], flex: _stretchOf(p.children[j]), first: j == 0),
        ]);
      }
      // a grid: the server's placement (row by row, a span that does not fit
      // starts a new row; phase D3b), the columns by their weights
      final columns = compact ? layout.columnsWhenCompact : layout.columns;
      final weights = columnWeightsOf(compact ? const [] : layout.columnWeights, columns);
      final placed = placeGrid([for (final c in p.children) _spanOf(c)], columns);
      final rows = <Widget>[];
      for (final row in gridRows(placed)) {
        final items = <Widget>[];
        var at = 0;
        for (final c in row) {
          items.add(_cell(p.children[c.index],
              flex: weights.sublist(c.column, c.column + c.span).fold(0, (a, b) => a + b), first: c.column == 0));
          at = c.column + c.span;
        }
        if (at < columns) items.add(Expanded(flex: weights.sublist(at).fold(0, (a, b) => a + b), child: const SizedBox.shrink()));
        rows.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: items));
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
    });
  }

  /// One cell of a row: node [n] with its [flex], a gap before it unless [first].
  Widget _cell(FormNodeDescription n, {required int flex, required bool first}) => Expanded(
      flex: flex,
      child: Padding(
          // a gap between the cells of a row
          padding: EdgeInsets.only(left: first ? 0 : 16),
          child: KeyedSubtree(
              key: ValueKey('cell.${n.key}'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _buildNodes([n])))));

  /// The column span hint of node [n] (1 without one).
  static int _spanOf(FormNodeDescription n) => switch (n) {
        ElementDescription e => e.columnSpan,
        PieceDescription p => p.columnSpan,
        FormRefDescription r => r.columnSpan,
        _ => 1,
      };

  /// The stretch hint of node [n] as a flex factor: an equal share (1) without one.
  static int _stretchOf(FormNodeDescription n) {
    final s = n is ElementDescription ? n.stretch : (n is PieceDescription ? n.stretch : 0);
    return s > 0 ? s : 1;
  }

  // ── Tabs (phase 3-9, renderables.md RN2.8, RN15.16 "3-9 built"; P17 A,
  // P134 A) ─────────────────────────────────────────────────────────────

  /// The open tab of each Tabs by its key; a Tabs without an entry (or whose
  /// entry is no longer drawn) opens its first visible tab. Not remembered
  /// beyond this view (P134 A), unless the caller keeps it ([FormRendererView.openTabs]).
  late final Map<String, String> _openTabs = widget.openTabs ?? {};

  /// Is Tab [tab] drawn? Its own rule and those of its containers let it
  /// show and at least one piece inside is shown (a Tab whose pieces are all
  /// hidden is not drawn, P134 A); in the Preview that shows hidden pieces
  /// every tab is drawn.
  bool _isTabShown(PieceDescription tab) {
    if (widget.preview && !widget.previewAsUser) return true;
    if (!_isKeyVisible(tab.key)) return false;
    bool shown(FormNodeDescription n) {
      if (n is ElementDescription) return _isElementVisible(n);
      if (n is ActionDescription) return true;
      if (n is FormRefDescription) return _isFormRefShown(n);
      if (n is PieceDescription) {
        if (!_isKeyVisible(n.key)) return false;
        if (n.kind == 'Tabs') return n.children.whereType<PieceDescription>().any(_isTabShown);
        return true;
      }
      return false;
    }

    return tab.children.any(shown);
  }

  /// Does Tab [tab] hold a field with a message (its own check, the
  /// mandatory check of Save, a rule's message)?
  bool _tabHasError(PieceDescription tab) =>
      tab.elements.any((e) =>
          (_elementFields[e.key]?.currentState?.hasError ?? false) || _controller.shownMessage(e.key) != null) ||
      // a FormRef in the tab with a child's message or its limits' (phase 3-10)
      _formRefsOf(tab.children).any((r) {
        final m = _controller.embedded[r.key];
        return m is FormRefModel && (m.limitMessage != null || m.children.any((c) => c.hasError));
      });

  /// The tabs of Tabs [tabs] that are drawn, in order.
  List<PieceDescription> _shownTabs(PieceDescription tabs) =>
      [for (final t in tabs.children) if (t is PieceDescription && t.kind == 'Tab' && _isTabShown(t)) t];

  /// The open tab of [tabs] among the [shown] ones (the first when none is chosen).
  String? _openTab(PieceDescription tabs, List<PieceDescription> shown) {
    final chosen = _openTabs[tabs.key];
    if (chosen != null && shown.any((t) => t.key == chosen)) return chosen;
    return shown.isEmpty ? null : shown.first.key;
  }

  /// After a blocked Save (P134 A): every Tabs opens its first drawn tab that
  /// holds an error, so the message is in view.
  void _openErrorTabs() {
    for (final tabs in _pieces(widget.form.content.nodes).where((p) => p.kind == 'Tabs')) {
      for (final t in _shownTabs(tabs)) {
        if (_tabHasError(t)) {
          _openTabs[tabs.key] = t.key;
          break;
        }
      }
    }
  }

  /// A Tabs piece: its tab row (a dropdown on a compact container, P11 A)
  /// and the page of the open tab. Every drawn tab's page is built (the
  /// others offstage), so its fields keep their values and are checked and
  /// saved. [fill]: the form fills the window, the open page shares the
  /// height it is given (its tables by their stretch hints).
  Widget _buildTabs(PieceDescription tabs, {required bool fill}) {
    final code = _scope;
    final shown = _shownTabs(tabs);
    final open = _openTab(tabs, shown);
    void choose(String key) {
      setState(() => _openTabs[tabs.key] = key);
      widget.onTabChanged?.call(tabs.key, key);
    }
    Widget mark(PieceDescription t) => _tabHasError(t)
        ? Padding(
            padding: const EdgeInsets.only(left: 6),
            child: testId('form.$code.tab.${t.key}.error',
                Icon(Icons.circle, size: 8, color: Theme.of(context).colorScheme.error, semanticLabel: 'has an error')))
        : const SizedBox.shrink();
    final bar = LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.hasBoundedWidth && constraints.maxWidth < kCompactWidth;
      if (compact) {
        return testId('form.$code.tabs.${tabs.key}', DropdownButton<String>(
          value: open,
          isExpanded: true,
          // the Preview switches tabs in every mode (DS3.11, phase D3b)
          onChanged: (k) => k == null ? null : choose(k),
          items: [
            for (final t in shown)
              DropdownMenuItem(
                value: t.key,
                child: testId('form.$code.tab.${t.key}', Row(children: [Flexible(child: Text(t.tabLabel)), mark(t)])),
              ),
          ],
        ));
      }
      final colors = Theme.of(context).colorScheme;
      return testId('form.$code.tabs.${tabs.key}', Container(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.outlineVariant))),
        child: Wrap(children: [
          for (final t in shown)
            testId('form.$code.tab.${t.key}', InkWell(
              onTap: () => choose(t.key),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                    border: Border(
                        bottom: BorderSide(color: t.key == open ? colors.primary : Colors.transparent, width: 2))),
                child: Semantics(
                  selected: t.key == open,
                  button: true,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(t.tabLabel,
                        style: TextStyle(
                            color: t.key == open ? colors.primary : null,
                            fontWeight: t.key == open ? FontWeight.w600 : FontWeight.normal)),
                    mark(t),
                  ]),
                ),
              ),
            ), keyed: true),
        ]),
      ));
    });
    Widget page(PieceDescription t) {
      final nodes = fill ? _buildFillNodes(t.children) : _buildNodes(t.children);
      return testId('form.$code.tab.${t.key}.content', fill
          ? FillColumn(children: nodes)
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: nodes));
    }

    final pages = [
      for (final t in shown)
        KeyedSubtree(
            key: ValueKey('tab.${t.key}'),
            child: Offstage(offstage: t.key != open, child: TickerMode(enabled: t.key == open, child: page(t)))),
    ];
    if (fill) {
      return FillColumn(children: [
        Padding(padding: const EdgeInsets.only(bottom: 12), child: bar),
        for (final (i, t) in shown.indexed) FillSlot(flex: t.key == open ? 1 : 0, tight: false, child: pages[i]),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.only(bottom: 12), child: bar),
      ...pages,
    ]);
  }

  // ── Wizard (phase 3-11, renderables.md RN10, RN15.16 "3-11 built"; P23 A,
  // P136 A, FD14 A) ─────────────────────────────────────────────────────

  /// The current step of the wizard by its key; null: the first drawn step.
  String? _wizardStep;

  /// The steps reached so far (with Next, or the first): a click in the step
  /// bar opens one of them at once (going back never checks, P136 A).
  final Set<String> _visitedSteps = {};

  /// The steps passed with Next (✓ in the bar).
  final Set<String> _passedSteps = {};

  /// A Finish was refused: the red line on top of the step it opened
  /// (P136 A); cleared on the next move.
  bool _finishRefused = false;

  /// Is this view a wizard (the form's only node is a Wizard, FD14 A)? Not
  /// for a FormRef's child and not in the configuration panel.
  PieceDescription? get _wizard =>
      widget.embedded || widget.layout == FormLayout.panel ? null : widget.form.wizard;

  /// The drawn steps of [w] in order: a step hidden by its rule (or whose
  /// pieces are all hidden) is skipped by Back and Next and left out of
  /// "Step n of m" and the summary (P136 A), as a Tab is.
  List<PieceDescription> _shownSteps(PieceDescription w) =>
      [for (final s in w.children) if (s is PieceDescription && s.kind == 'Step' && _isTabShown(s)) s];

  /// The current step among the [shown] ones (the first when none is chosen
  /// or the chosen one is no longer drawn).
  String? _currentStep(List<PieceDescription> shown) {
    final chosen = _wizardStep;
    if (chosen != null && shown.any((s) => s.key == chosen)) return chosen;
    return shown.isEmpty ? null : shown.first.key;
  }

  /// Opens step [key] (a move: the red line of a refused Finish goes).
  void _goToStep(String key) => setState(() {
        _wizardStep = key;
        _visitedSteps.add(key);
        _finishRefused = false;
        _submitResult = null;
      });

  /// Next (P23 A, P136 A): checks the current step only, the same checks as
  /// Save (mandatory fields and value formats in the form, the rules on the
  /// server, a FormRef's limits and its children), but only for the fields of
  /// this step; fields of later steps are not checked yet. The server check
  /// always runs (so a refused Next is one check of the form's "checking"
  /// marker as well). Moves on when nothing of this step has a message.
  Future<void> _onNext(PieceDescription w) async {
    if (_saving) return;
    final shown = _shownSteps(w);
    final current = _currentStep(shown);
    final index = shown.indexWhere((s) => s.key == current);
    if (index < 0 || index + 1 >= shown.length) return;
    final step = shown[index];
    final next = shown[index + 1].key;
    if (widget.preview) {
      _goToStep(next);
      return;
    }
    var valid = true;
    final keys = <String>[];
    for (final e in step.elements) {
      if (!_isElementVisible(e)) continue;
      keys.add(e.key);
      final own = _elementFields[e.key]?.currentState;
      if (own != null && !own.validate()) valid = false;
      final inner = _elementForms[e.key]?.currentState;
      if (inner != null && !inner.validate()) valid = false;
    }
    final refs = [for (final r in _formRefsOf(step.children)) if (_isFormRefShown(r)) _formRefModel(r)];
    for (final m in refs) {
      if (!m.validate()) valid = false;
    }
    setState(() {
      _typing.clear();
      _controller.showMessages(keys);
    });
    _saving = true;
    try {
      await _controller.track(() async {
        final results = await Future.wait([
          _check(),
          for (final m in refs) m.check().then<Map<String, String>?>((ok) => ok ? const {} : null),
        ]);
        if (!mounted) return;
        final messages = results.first ?? const <String, String>{};
        final blocked = keys.any(messages.containsKey) || results.skip(1).any((r) => r == null);
        setState(() => _controller.showMessages(keys.where(messages.containsKey)));
        if (!valid || blocked) {
          _announceFirstMessage();
          return;
        }
        _passedSteps.add(step.key);
        _goToStep(next);
      });
    } finally {
      _saving = false;
    }
  }

  /// Back: the step before (what was typed stays; never checks).
  void _onBack(PieceDescription w) {
    final shown = _shownSteps(w);
    final index = shown.indexWhere((s) => s.key == _currentStep(shown));
    if (index > 0) _goToStep(shown[index - 1].key);
  }

  /// After a refused Finish (P136 A): opens the first drawn step (in step
  /// order) that holds an error and shows the red line on it; an error that
  /// belongs to no field leaves the wizard on its last step (the text under
  /// the buttons, as today's "Not saved:").
  void _openErrorStep() {
    final w = _wizard;
    if (w == null) return;
    for (final s in _shownSteps(w)) {
      if (_tabHasError(s)) {
        _wizardStep = s.key;
        _visitedSteps.add(s.key);
        _finishRefused = true;
        return;
      }
    }
  }

  /// Cancel (P136 A): asks "Discard the new …?" once a field was changed,
  /// else closes at once; nothing is in the database either way (one
  /// transaction at Finish).
  Future<void> _onCancel() async {
    if (_controller.hasUnsavedChanges) {
      final entity = widget.form.entityValue;
      final what = entity == null || entity.isEmpty ? 'record' : entity.toLowerCase();
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Unsaved changes'),
          content: Text('Discard the new $what?'),
          actions: [
            testId('dialog.cancel', ActionButton(
              action: literalAction('Cancel', () async => Navigator.pop(ctx, false)),
              kind: ActionButtonKind.text,
            )),
            testId('dialog.confirm', ActionButton(
              action: literalAction('Discard', () async => Navigator.pop(ctx, true), icon: 'back'),
              kind: ActionButtonKind.text,
              destructive: true,
            )),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    widget.onCancel?.call();
  }

  /// The wizard: its step bar (on a compact container one line "Step n of
  /// m · label" with a thin progress line, P136 A), the summary of the
  /// earlier steps on the last one (when its flag is on), and the page of the
  /// current step. Every drawn step's page is built (the others offstage), so
  /// its fields keep their values and are checked and saved at Finish.
  Widget _buildWizard(PieceDescription w) {
    final code = _scope;
    final shown = _shownSteps(w);
    final current = _currentStep(shown);
    if (current != null) _visitedSteps.add(current);
    final index = shown.indexWhere((s) => s.key == current);
    final colors = Theme.of(context).colorScheme;
    Widget errorMark(PieceDescription s) => _tabHasError(s)
        ? Padding(
            padding: const EdgeInsets.only(left: 6),
            child: testId('form.$code.step.${s.key}.error',
                Text('!', style: TextStyle(color: colors.error, fontWeight: FontWeight.bold), semanticsLabel: 'has an error')))
        : const SizedBox.shrink();
    final bar = LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.hasBoundedWidth && constraints.maxWidth < kCompactWidth;
      if (compact) {
        final step = index < 0 ? null : shown[index];
        final hasError = step != null && _tabHasError(step);
        return testId('form.$code.wizard', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
                child: Text(step == null ? '' : 'Step ${index + 1} of ${shown.length} · ${step.tabLabel}',
                    style: const TextStyle(fontWeight: FontWeight.w600))),
            if (step != null) errorMark(step),
            if (!widget.preview)
              testId('form.$code.wizard.cancel', IconButton(
                icon: const Icon(Icons.close, size: 20),
                tooltip: 'Cancel',
                onPressed: _onCancel,
              ), keyed: true),
          ]),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: shown.isEmpty ? 0 : (index + 1) / shown.length,
            minHeight: 3,
            color: hasError ? colors.error : null,
          ),
        ]));
      }
      return testId('form.$code.wizard', Container(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.outlineVariant))),
        child: Wrap(children: [
          for (final (i, s) in shown.indexed)
            testId('form.$code.step.${s.key}', InkWell(
              // a step already reached opens at once; a later one only with Next (P136 A)
              onTap: s.key != current && (_visitedSteps.contains(s.key) || widget.preview) ? () => _goToStep(s.key) : null,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                    border: Border(
                        bottom: BorderSide(color: s.key == current ? colors.primary : Colors.transparent, width: 2))),
                child: Semantics(
                  selected: s.key == current,
                  button: true,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (_passedSteps.contains(s.key) && !_tabHasError(s))
                      testId('form.$code.step.${s.key}.done', Icon(Icons.check, size: 16, color: colors.primary))
                    else
                      Text('${i + 1}', style: TextStyle(color: s.key == current ? colors.primary : colors.outline)),
                    const SizedBox(width: 6),
                    Text(s.tabLabel,
                        style: TextStyle(
                            color: s.key == current
                                ? colors.primary
                                : (_visitedSteps.contains(s.key) ? null : colors.outline),
                            fontWeight: s.key == current ? FontWeight.w600 : FontWeight.normal)),
                    errorMark(s),
                  ]),
                ),
              ),
            ), keyed: true),
        ]),
      ));
    });
    Widget page(int i, PieceDescription s) {
      final last = i == shown.length - 1;
      return testId('form.$code.step.${s.key}.content', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_finishRefused && s.key == current)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: testId('form.$code.wizard.notSaved', Text(
                'Not saved. A value in the step "${s.tabLabel}" needs a fix, so the wizard opened this step. Nothing was written.',
                style: TextStyle(color: colors.error))),
          ),
        if (last && w.summary && i > 0) _buildSummary(shown.sublist(0, i)),
        ..._buildNodes(s.children),
      ]));
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.only(bottom: 12), child: bar),
      for (final (i, s) in shown.indexed)
        KeyedSubtree(
            key: ValueKey('step.${s.key}'),
            child: Offstage(offstage: s.key != current, child: TickerMode(enabled: s.key == current, child: page(i, s)))),
    ]);
  }

  /// The summary of the earlier [steps] on the last step (P136 A): each step
  /// as one block with its shown fields and their values as shown (a
  /// select's record text), and an "Edit" link that opens that step.
  Widget _buildSummary(List<PieceDescription> steps) {
    final code = _scope;
    final theme = Theme.of(context);
    return testId('form.$code.wizard.summary', Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('SUMMARY OF THE STEPS BEFORE',
            style: TextStyle(fontSize: 11, letterSpacing: 0.8, color: theme.colorScheme.outline)),
        for (final (i, s) in steps.indexed) ...[
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text('${i + 1} · ${s.tabLabel}', style: const TextStyle(fontWeight: FontWeight.w600))),
            if (!widget.preview)
              testId('form.$code.step.${s.key}.edit', TextButton(
                onPressed: () => _goToStep(s.key),
                child: const Text('Edit'),
              ), keyed: true),
          ]),
          Wrap(spacing: 16, runSpacing: 2, children: [
            for (final e in s.elements)
              if (_isElementVisible(e) && e.type != DataFormElementType.grid)
                Text.rich(TextSpan(children: [
                  TextSpan(text: '${e.label} ', style: TextStyle(color: theme.colorScheme.outline)),
                  TextSpan(text: _summaryText(e)),
                ])),
            for (final r in _formRefsOf(s.children))
              if (_isFormRefShown(r))
                Text('${r.title}: ${_formRefModel(r).entries().length} entries'),
          ]),
        ],
      ]),
    ));
  }

  /// A field's value as the summary shows it: a select's record text (as
  /// the select showed it, else the evaluation's), a list joined, empty "–".
  String _summaryText(ElementDescription e) {
    final v = _values[e.key];
    if (_isEmptyValue(v)) return '–';
    final label = _displayLabels[e.key] ?? _elementState(e.key)?.label;
    if (label != null && label.isNotEmpty) return label;
    final option = _elementState(e.key)?.options?.where((o) => o.id.toString() == v.toString()).firstOrNull;
    if (option != null) return option.label;
    if (v is List) return v.join(', ');
    if (v is bool) return v ? 'yes' : 'no';
    return '$v';
  }

  /// The wizard's buttons (P136 A; framework actions, not configured):
  /// Cancel (on a compact container the ✕ of the bar), Back (off on the
  /// first step) and Next, or Finish on the last drawn step. [phone]: Back
  /// and Next share the row, each half wide.
  Widget _buildWizardButtons(PieceDescription w, {bool phone = false}) {
    final code = _scope;
    final shown = _shownSteps(w);
    final index = shown.indexWhere((s) => s.key == _currentStep(shown));
    final last = index >= shown.length - 1;
    final back = _actionModels.putIfAbsent('wizard.back', () => literalAction('Back', () async => _onBack(w), icon: 'back'));
    back.setEnabled(index > 0);
    final next = _actionModels.putIfAbsent('wizard.next', () => literalAction('Next', () => _onNext(w)));
    final finish = _actionModels.putIfAbsent('wizard.finish', () => literalAction('Finish', _onSubmit, icon: 'save'));
    final cancel = _actionModels.putIfAbsent('wizard.cancel', () => literalAction('Cancel', _onCancel));
    final backButton = testId('form.$code.wizard.back', ActionButton(key: const ValueKey('wizard.back'), action: back, kind: ActionButtonKind.text));
    final forward = last
        ? (widget.preview
            ? null
            : testId('form.$code.wizard.finish', ActionButton(key: const ValueKey('wizard.finish'), action: finish)))
        : testId('form.$code.wizard.next', ActionButton(key: const ValueKey('wizard.next'), action: next));
    if (phone) {
      return Row(children: [
        Expanded(child: backButton),
        const SizedBox(width: 8),
        Expanded(child: forward ?? const SizedBox.shrink()),
      ]);
    }
    return Wrap(spacing: 8, runSpacing: 8, children: [
      if (!widget.preview)
        testId('form.$code.wizard.cancel', ActionButton(key: const ValueKey('wizard.cancel'), action: cancel, kind: ActionButtonKind.text)),
      backButton,
      if (forward != null) forward,
    ]);
  }

  // ── Fill window (phase 3-9, renderables.md RN4, P12 A, P134 A) ─────────

  /// The least height of a table that shares the window's height: its
  /// header and about three rows. Below the tables' least heights the form
  /// scrolls as one page.
  static const double fillTableMinHeight = 240;

  /// The widest a row of input fields gets in a form that fills the window
  /// (as the whole form in scroll mode).
  static const double fieldRowMaxWidth = 960;

  /// The tables that share the window's height: those standing directly in
  /// the content slot or in a tab's content of a Tabs there (a table inside a
  /// Group or Box keeps its own height).
  late final Set<String> _fillTables = () {
    if (!widget.form.fillsWindow) return const <String>{};
    final out = <String>{};
    void level(List<FormNodeDescription> nodes) {
      for (final n in nodes) {
        if (n is ElementDescription && n.type == DataFormElementType.grid) out.add(n.key);
        if (n is PieceDescription && n.kind == 'Tabs') {
          for (final t in n.children) {
            if (t is PieceDescription) level(t.children);
          }
        }
      }
    }

    level(widget.form.content.nodes);
    return out;
  }();

  /// The nodes of a level that shares the height (the content slot, an open
  /// tab's page): a shown table and a Tabs take a share by their stretch
  /// hint (1 : 1 without hints), every other row its own height, a row of
  /// input fields or pieces at most [fieldRowMaxWidth] wide.
  List<Widget> _buildFillNodes(List<FormNodeDescription> nodes) {
    final out = <Widget>[];
    var run = <FormNodeDescription>[];
    void flush() {
      if (run.isEmpty) return;
      for (final w in _buildNodes(run)) {
        out.add(Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: fieldRowMaxWidth), child: w)));
      }
      run = [];
    }

    for (final n in nodes) {
      if (n is ElementDescription && _fillTables.contains(n.key)) {
        flush();
        if (!_isShown(n)) continue;
        out.add(FillSlot(
          key: ValueKey('fill.${n.key}'),
          flex: _stretchOf(n),
          minHeight: fillTableMinHeight,
          child: LayoutBuilder(
              builder: (context, constraints) => _FillHeight(
                  height: constraints.maxHeight,
                  child: testId('field.$_scope.${n.key}', _buildField(n)))),
        ));
      } else if (n is PieceDescription && n.kind == 'Tabs') {
        flush();
        if (!_isPieceShown(n)) continue;
        out.add(FillSlot(
            key: ValueKey('fill.${n.key}'),
            flex: _stretchOf(n),
            tight: false,
            child: testId('field.$_scope.${n.key}', _buildContainer(n, fill: true))));
      } else {
        run.add(n);
      }
    }
    flush();
    return out;
  }

  /// Rows as configured (breakBefore), without the hidden elements. Rows
  /// and columns are keyed by element, so an element that appears or
  /// disappears never rebuilds the others (they keep focus and cursor).
  /// With the defaults (no break, 12 columns) every field takes a whole
  /// row: the stacked FormLayout.
  List<Widget> _buildRows(List<ElementDescription> pieces) {
    final groups = <List<ElementDescription>>[];
    for (final e in pieces) {
      if (groups.isEmpty || e.breakBefore) groups.add([]);
      groups.last.add(e);
    }
    return [
      for (final g in groups)
        if (g.any(_isShown)) _buildRow(g.first.key, g.where(_isShown).toList()),
    ];
  }

  /// Drawn: visible, or hidden in the Preview while it shows hidden pieces dimmed.
  bool _isShown(ElementDescription e) => _isElementVisible(e) || (widget.preview && !widget.previewAsUser);

  Widget _buildRow(String rowKey, List<ElementDescription> elements) {
    // The config panel: one field under the other, no gutter, the message
    // place under each field (VR7.2) as the gap the panel had between them
    if (widget.layout == FormLayout.panel) {
      return KeyedSubtree(
          key: ValueKey('row.$rowKey'),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final e in elements)
              KeyedSubtree(
                  key: ValueKey('col.${e.key}'),
                  child: testId('field.$_scope.${e.key}', _buildField(e))),
          ]));
    }
    return KeyedSubtree(key: ValueKey('row.$rowKey'), child: FB5Row(
      classNames: 'g-3',
      children: elements
          .map((e) => FB5Col(
              key: ValueKey('col.${e.key}'),
              classNames: 'col-12 col-md-${e.cols}',
              child: testId('field.$_scope.${e.key}', _buildField(e))))
          .toList(),
    ));
  }

  /// The field label; mandatory fields are marked with " *".
  String _label(ElementDescription e) => e.mandatory ? '${e.label} *' : e.label;

  /// A value model on field [e] of the record (widgetLibrary.md WG4.1):
  /// [read] turns the record's value into the widget's type; the widget's
  /// changes go to [_updateValue] (or [write]).
  ValueModel<T> _model<T>(ElementDescription e, T Function(dynamic v) read,
          {void Function(T v, ChangedBy? how)? write}) =>
      BoundValueModel<T>(
          read: () => read(_values[e.key]),
          write: write ?? (v, how) => _updateValue(e.key, v, how: how));

  /// The label of [e] as the widgets take it (with " *" when mandatory).
  core.Text _labelText(ElementDescription e) => core.Text.literal(_label(e));

  static String? _asString(dynamic v) => v?.toString();

  static bool _isEmptyValue(dynamic v) =>
      v == null || (v is String && v.trim().isEmpty) || (v is List && v.isEmpty);

  /// One element: a focus wrapper around all of it (leaving it starts the
  /// check, VR7.1), the mandatory check of Save, and the message place
  /// under the field, which is always there (VR7.2). The structure is the
  /// same whatever the state, so a message never rebuilds the field.
  Widget _buildField(ElementDescription e) {
    if (!widget.preview) return _buildLiveField(e);
    // The Preview: inert, a hidden piece dimmed with a crossed-out eye (FD4 C)
    final field = e.type == DataFormElementType.grid
        ? _buildLiveField(e)
        : ExcludeFocus(child: IgnorePointer(child: _buildLiveField(e)));
    if (_isElementVisible(e)) return field;
    return testId(
      'field.$_scope.${e.key}.hidden',
      Stack(children: [
        Opacity(opacity: 0.4, child: field),
        const Positioned(
          right: 0,
          top: 0,
          child: Tooltip(
            message: 'hidden for this record (its visibility rule)',
            child: Icon(Icons.visibility_off, size: 16),
          ),
        ),
      ]),
    );
  }

  Widget _buildLiveField(ElementDescription e) {
    final node = _elementFocus.putIfAbsent(
        e.key, () => FocusNode(debugLabel: 'element ${e.key}', canRequestFocus: false, skipTraversal: true));
    final redraw = _redraws.putIfAbsent(e.key, _Redraw.new);
    final elementForm = _elementForms.putIfAbsent(e.key, GlobalKey<FormState>.new);
    // The element's node is the nearest core node of its widgets
    // (context.emit, WG11.4)
    return CoreNodeScope(
      node: _controller.element(e.key),
      child: Focus(
      focusNode: node,
      onFocusChange: (hasFocus) => _onElementFocusChange(e, hasFocus),
      child: FormField<Object?>(
        key: _elementFields.putIfAbsent(e.key, GlobalKey<FormFieldState<Object?>>.new),
        // Mandatory: checked in the form before saving (the server checks too).
        validator: (_) {
          if (!e.mandatory || !_canEdit(e) || widget.contextBindings.containsKey(e.key)) return null;
          return _isEmptyValue(_values[e.key]) ? '${e.label} is mandatory' : null;
        },
        // Redrawn on its own when its value changes (budget WG9.4)
        builder: (state) => ListenableBuilder(
          listenable: redraw,
          builder: (context, _) {
            // A mandatory message goes once the field has a value
            final mandatory = state.hasError && _isEmptyValue(_values[e.key]) ? state.errorText : null;
            return FieldMessage(
              testIdBase: 'field.$_scope.${e.key}',
              message: mandatory ?? _messageFor(e),
              child: _ElementForm(
                key: elementForm,
                child: Builder(builder: (context) => _buildFieldWidget(context, e)),
              ),
            );
          },
        ),
      ),
    ));
  }

  /// An element drawn by a builder of the widget registry (WG12.2): a
  /// display element (Alert, Badge, Chip, Card, status dot; WG8.1) with its
  /// value from the record (a dotted binding's from the evaluation), never
  /// written, or an element type an application registered. The display
  /// renderer is the one the element's `renderer` names, else the plain one.
  Widget _registryWidget(BuildContext context, ElementDescription e, ElementWidgetBuilder builder,
      WidgetRegistry registry) {
    final display = displayElementTypes.contains(e.type);
    return builder(ElementWidgetRequest(
      context: context,
      element: e,
      formCode: widget.form.code ?? '',
      model: display ? _model<Object?>(e, (v) => v, write: (_, __) {}) : _model<Object?>(e, (v) => v),
      label: _labelText(e),
      testIdBase: 'field.$_scope.${e.key}',
      renderer: (e.renderer == null ? null : registry.renderer(e.renderer!)) ?? plainDisplay,
    ));
  }

  Widget _buildFieldWidget(BuildContext context, ElementDescription e) {
    // Unknown or missing type: a visible placeholder, not a guessed field
    if (e.unknownType != null) {
      return Padding(
        padding: EdgeInsets.zero,
        child: testId('field.$_scope.${e.key}.unknownType', InputDecorator(
          decoration: InputDecoration(
            labelText: e.label,
            errorText: "Unknown element type '${e.unknownType}': check the configuration",
          ),
          child: const SizedBox(height: 20),
        )),
      );
    }
    // Binding to an attribute that does not exist: shown, never written
    if (e.bindingProblem != null && e.type != DataFormElementType.grid) {
      return Padding(
        padding: EdgeInsets.zero,
        child: testId('field.$_scope.${e.key}.brokenBinding', InputDecorator(
          decoration: InputDecoration(
            labelText: e.label,
            errorText: 'Data binding broken: ${e.bindingProblem}',
            errorMaxLines: 3,
          ),
          child: const SizedBox(height: 20),
        )),
      );
    }
    // Display elements (widgetLibrary.md WG8.1) show their value, whatever
    // their editability; their widgets come from the registry (WG12.2)
    final registry = WidgetRegistry.of(context);
    final registered = registry.elementBuilder(e.widget);
    if (displayElementTypes.contains(e.type)) {
      return registered == null ? const SizedBox.shrink() : _registryWidget(context, e, registered, registry);
    }
    // Context-bound fields are rendered as read-only
    final isBound = widget.contextBindings.containsKey(e.key);
    if (isBound) {
      final boundValue = widget.contextBindings[e.key];
      if (boundValue == null) {
        // Parent has no ID yet — show placeholder
        return Padding(
          padding: EdgeInsets.zero,
          child: TextFormField(
            initialValue: '(will be assigned on save)',
            decoration: InputDecoration(
              labelText: e.label,
              suffixIcon: const Icon(Icons.lock, size: 16, color: Colors.grey),
            ),
            enabled: false,
          ),
        );
      }
      if (e.type == DataFormElementType.entitySelect) {
        return _lockedSelectText(e);
      }
      return Padding(
        padding: EdgeInsets.zero,
        child: TextFormField(
          initialValue: boundValue.toString(),
          decoration: InputDecoration(
            labelText: e.label,
            suffixIcon: const Icon(Icons.lock, size: 16, color: Colors.grey),
          ),
          enabled: false,
        ),
      );
    }
    // Not editable (editability off, or its rule says no for this record):
    // shown with a lock. A read-only dotted binding such as
    // producer.company.foundedYear follows the related select.
    if (!_canEdit(e) && e.type != DataFormElementType.grid) {
      final v = _values[e.key];
      if (e.type == DataFormElementType.entitySelect) {
        return _lockedSelectText(e);
      }
      final locked = LockedValue(
          label: core.Text.literal(e.label),
          text: displayText(v),
          testIdBase: 'field.$_scope.${e.key}');
      final writer = _writtenBy(e);
      return Padding(
        padding: EdgeInsets.zero,
        // Plain text, not a disabled input: readable for screen readers and tests.
        child: writer == null
            ? locked
            : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                locked,
                testId('field.$_scope.${e.key}.writtenBy',
                    Text('edited in another place', style: TextStyle(fontSize: 11, color: Colors.grey.shade600))),
              ]),
      );
    }
    // An element type the application registered (WG12.2) replaces the
    // built-in widget below
    if (registered != null && e.type != DataFormElementType.grid) {
      return Padding(padding: EdgeInsets.zero, child: _registryWidget(context, e, registered, registry));
    }
    final value = _values[e.key];
    return Padding(
      padding: EdgeInsets.zero,
      child: switch (e.type) {
        // A text with completions (code-only, WG8.2): its completions and
        // their prefix come with the evaluation
        DataFormElementType.inputString when e.widget == ConfigForms.textWithCompletions =>
          CompletionTextField(
            model: _model(e, _asString),
            label: _labelText(e),
            completions: [
              for (final c in (_controller.evaluation(e.key)?.json['completions'] as List?) ?? const [])
                FieldCompletion.fromJson((c as Map).cast<String, Object?>()),
            ],
            prefix: _controller.evaluation(e.key)?.json['prefix'] as String?,
            testIdBase: 'field.$_scope.${e.key}',
          ),
        DataFormElementType.inputString => TextInputField(
            model: _model(e, _asString),
            label: _labelText(e),
          ),
        DataFormElementType.inputNumber => NumberField(
            model: _model<Object?>(e, (v) => v),
            label: _labelText(e),
            onTyping: () => _typing.add(e.key), // typing hides the field's own message
          ),
        DataFormElementType.inputEmail => TextInputField(
            model: _model(e, _asString),
            label: _labelText(e),
            keyboardType: TextInputType.emailAddress,
          ),
        DataFormElementType.inputPassword => PasswordField(
            model: _model(e, _asString),
            label: _labelText(e),
          ),
        DataFormElementType.textarea => TextInputField(
            model: _model(e, _asString),
            label: _labelText(e),
            alignLabelWithHint: true,
            maxLines: e.rows ?? 3,
          ),
        DataFormElementType.select when e.listSource(widget.form.code ?? '') is ProviderList =>
          _providerSelect(e),
        DataFormElementType.select =>
          SelectField(model: _model(e, _asString), label: _labelText(e), options: e.options),
        DataFormElementType.multiSelect =>
          MultiSelectField(model: _model(e, _asStringList), label: _labelText(e), options: e.options),
        DataFormElementType.checkboxGroup =>
          CheckboxGroupField(model: _model(e, _asStringList), label: _labelText(e), options: e.options),
        DataFormElementType.radioGroup =>
          RadioGroupField(model: _model(e, _asString), label: _labelText(e), options: e.options),
        DataFormElementType.checkbox => CheckboxField(model: _model(e, _asBool), label: _labelText(e)),
        DataFormElementType.toggle => ToggleField(model: _model(e, _asBool), label: _labelText(e)),
        DataFormElementType.datePicker => DateField(model: _model(e, _asString), label: _labelText(e)),
        DataFormElementType.timePicker => TimeField(model: _model(e, _asString), label: _labelText(e)),
        DataFormElementType.dateTimePicker =>
          DateTimeField(model: _model(e, _asString), label: _labelText(e)),
        DataFormElementType.dateRangePicker =>
          DateRangeField(model: _model(e, _asString), label: _labelText(e)),
        DataFormElementType.slider => SliderField(
            model: _model<double?>(e, (v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}')),
            label: _labelText(e),
            min: e.min ?? 0.0,
            max: e.max ?? 100.0,
            onChangeEnd: (_) => _check(), // checked when let go (VR7.1)
          ),
        DataFormElementType.rating => RatingField(
            model: _model<int?>(e, (v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0),
            label: _labelText(e),
            max: e.max?.toInt() ?? 5,
          ),
        DataFormElementType.datePickerYearMonth =>
          YearMonthField(model: _model(e, _asString), label: _labelText(e)),
        DataFormElementType.yearPicker => YearPickerField(
            model: _model<num?>(e, (v) => v is num ? v : num.tryParse('${v ?? ''}')),
            label: _labelText(e),
            testIdBase: 'field.$_scope.${e.key}',
          ),
        DataFormElementType.entitySelect => _EntitySelectField(
            key: ValueKey('${e.key}_${_reloadCounters[e.key] ?? 0}_$_initialEvaluationDone'),
            label: _label(e),
            providerCode: e.entityProviderRef ?? '',
            rendererCode: e.entityRendererRef ?? '',
            initialValue: value != null
                ? int.tryParse(value.toString())
                : null,
            onChanged: (v) => _updateValue(e.key, v),
            onSaved: (_) {},
            onLabelChanged: (label) => _displayLabels[e.key] = label,
            dataFormCode: widget.form.code,
            // Its list asked by element (WG5.3): the options from the
            // evaluation, the matches of a search through the data source
            // (EntitySelectCandidates)
            fetchCandidates: (term) => switch (_data) {
                  final EntityFormDataSource data =>
                    data.candidates(e.key, _values, search: term, entityId: widget.entityId),
                  final data => data.candidates(e.key, _values, search: term),
                },
            preloadedOptions: _elementState(e.key)?.options,
            waitForOptions: !_initialEvaluationDone,
            searchable: _elementState(e.key)?.searchable ?? false,
            currentLabel: _elementState(e.key)?.label,
            elementCode: e.key,
          ),
        // Display elements are drawn above (_registryWidget)
        DataFormElementType.alert ||
        DataFormElementType.badge ||
        DataFormElementType.chip ||
        DataFormElementType.card ||
        DataFormElementType.statusDot =>
          const SizedBox.shrink(),
        // The form grid on list models (widgetLibrary.md WG4.1): stored
        // rows through the data source, pending rows from the controller.
        DataFormElementType.grid => FormGrid(
            // its share of the window's height in a form that fills it (phase
            // 3-9): the field's height without its message place
            height: _FillHeight.of(context) == null ? null : (_FillHeight.of(context)! - 24).clamp(0, double.infinity),
            label: e.label,
            title: _tableSlot(e.tableTitle),
            empty: _tableSlot(e.tableEmpty),
            footer: _tableSlot(e.tableFooter),
            headerActions: _tableHeaderActions(e),
            rowActions: _tableRowActions(e),
            deleteIcon: _frameworkAction(e.tableRowActions, ActionDescription.delete),
            dataFormCode: widget.form.code ?? '',
            elementCode: e.key,
            entityId: widget.entityId,
            dataSource: _data,
            values: _values,
            tableColumns: e.tableColumns,
            addTooltip: _rowFormTitle(e) == null ? 'Add' : 'Add ${_rowFormTitle(e)}',
            // "+" if the table names its row form and allows adding; edit
            // whenever it names one (G9.6). The parent link comes from the
            // table's parentReference (G9), not from a context binding.
            // A read-only table (not editable) has neither, nor delete (G9.8.4).
            // Since phase 3-8 the table's actions slots say which of them it
            // has (its flags); a description without them as before.
            onAddRow: _canAddRow(e) && _frameworkAction(e.tableActions, ActionDescription.add)
                ? () => _addRow(e)
                : null,
            onEditAction: _canEditRow(e) && _frameworkAction(e.tableRowActions, ActionDescription.edit)
                ? (int rowEntityId) => _editRow(e, rowEntityId)
                : null,
            onDeleteAction: widget.onGridDelete != null && !e.isReadOnlyGrid
                    && (_frameworkAction(e.tableRowActions, ActionDescription.delete)
                        || _storedAction(e.tableRowActions, ActionDescription.delete))
                ? (int rowEntityId) async {
                    final error = await widget.onGridDelete!(
                      dataFormCode: widget.form.code ?? '',
                      elementCode: e.key,
                      entityId: rowEntityId,
                    );
                    // A deleted row may change what the form shows (a table
                    // visible while it has rows): evaluate again with the
                    // table as the changed element (gridElement.md G9.8.3).
                    // An added row needs nothing: the form is built anew
                    // when the row form closes.
                    if (error == null && mounted) _evaluateForm(changedElement: e.key);
                    return error;
                  }
                : null,
            pending: _controller.pending,
            onRemovePending: widget.onRemovePending != null
                ? (int index) => widget.onRemovePending!(e.key, index)
                : null,
          ),
      },
    );
  }

  // ---- a table's slots (renderables.md RN2.8, RN15.16 "3-8 built"; phase 3-8) ----

  /// May table [e] open its row form for a new row ("+" if the table names
  /// its row form and allows adding, G9.6; not a read-only table, G9.8.4)?
  bool _canAddRow(ElementDescription e) =>
      widget.onGridAction != null && _rowForm(e) != null && !e.isReadOnlyGrid && (e.dataFormRef == null || e.allowAdd);

  /// May table [e] open its row form for a row (whenever it names one, G9.6)?
  bool _canEditRow(ElementDescription e) => widget.onGridAction != null && _rowForm(e) != null && !e.isReadOnlyGrid;

  void _addRow(ElementDescription e) {
    final title = _rowFormTitle(e);
    widget.onGridAction!(
      targetDataFormRef: _rowForm(e)!,
      childLabel: title != null ? 'New $title' : null,
      sourceElementCode: e.key,
      parentReference: e.parentReference,
    );
  }

  void _editRow(ElementDescription e, int rowEntityId) {
    widget.onGridAction!(
      targetDataFormRef: _rowForm(e)!,
      entityId: rowEntityId,
      childLabel: _rowFormTitle(e),
      sourceElementCode: e.key,
      parentReference: e.parentReference,
    );
  }

  /// Does the table's actions [slot] hold the framework's action [type] (its
  /// flag is on)? A description without the slot (before 3-8): yes.
  static bool _frameworkAction(List<ActionDescription>? slot, String type) =>
      slot == null || slot.any((a) => a.framework && a.type == type);

  /// Does [slot] hold a stored extra Action of [type]?
  static bool _storedAction(List<ActionDescription>? slot, String type) =>
      slot != null && slot.any((a) => !a.framework && a.type == type);

  /// The form's title slot (0.9.0, decision REL-fixes2 A): what the
  /// evaluation filled for it, in the text role title (the slot's default
  /// role: the type token title, medium weight, the strong text colour),
  /// above the content; null when no title is stored or it shows nothing.
  /// Drawn on a page, in the panel and the Preview and above a wizard's step
  /// bar; a FormRef's child (embedded) never draws it, the card it sits in
  /// has its own label.
  Widget? _buildTitle() {
    final slot = widget.form.title;
    if (slot == null) return null;
    final filled = _elementState(slot.key)?.filled;
    if (filled == null) return null;
    final colors = FieldColors.of(context);
    return testId('form.$_scope.title', Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: DefaultTextStyle.merge(
        style: TextStyle(fontSize: colors.type.title, fontWeight: FontWeight.w500, color: colors.strongText),
        child: RenderedView.fromJson(filled, context: RenderContext.page),
      ),
    ));
  }

  /// A table's title, empty or footer slot: what the evaluation filled
  /// under the slot's code (context page); null without the slot.
  Widget? _tableSlot(PieceDescription? slot) {
    if (slot == null) return null;
    final filled = _elementState(slot.key)?.filled;
    return filled == null ? const SizedBox.shrink() : RenderedView.fromJson(filled, context: RenderContext.page);
  }

  /// The stored extra Actions of a table's actions slot (type ADD): a button
  /// with its word (else "Add") that opens the row form like the "+";
  /// test id `grid.<form>.<table>.action.<code>`. Inert in the Preview.
  List<Widget> _tableHeaderActions(ElementDescription e) {
    final out = <Widget>[];
    for (final a in e.tableActions ?? const <ActionDescription>[]) {
      if (a.framework || a.type != ActionDescription.add || !_canAddRow(e)) continue;
      Widget button = testId(
          'grid.$_scope.${e.key}.action.${a.key}',
          ActionButton(
            key: ValueKey('action.${a.key}'),
            action: literalAction(a.label ?? 'Add', () async => _addRow(e), icon: 'add'),
            kind: a.styleOrDefault == 'PRIMARY' ? ActionButtonKind.elevated : ActionButtonKind.text,
            destructive: a.styleOrDefault == 'DESTRUCTIVE',
          ));
      if (widget.preview) button = ExcludeFocus(child: IgnorePointer(child: button));
      out.add(button);
    }
    return out;
  }

  /// The stored extra Actions of a table's rowActions slot: EDIT opens the
  /// row form, DELETE deletes after the row delete's confirmation.
  List<GridRowAction> _tableRowActions(ElementDescription e) => [
        for (final a in e.tableRowActions ?? const <ActionDescription>[])
          if (!a.framework && a.type == ActionDescription.edit && _canEditRow(e))
            GridRowAction(code: a.key, label: a.label ?? 'Edit', onRun: (id) => _editRow(e, id),
                destructive: a.styleOrDefault == 'DESTRUCTIVE')
          else if (!a.framework && a.type == ActionDescription.delete && widget.onGridDelete != null && !e.isReadOnlyGrid)
            GridRowAction(code: a.key, label: a.label ?? 'Delete', delete: true, destructive: true),
      ];

  /// A select of a coded form whose list is asked by name (WG5.3): its
  /// entries come with the first evaluation; until then it shows that it
  /// loads, and without them it says they could not be loaded (WG5.4).
  Widget _providerSelect(ElementDescription e) {
    final items = _controller.evaluation(e.key)?.json['options'] as List?;
    if (items == null) {
      return InputDecorator(
        decoration: InputDecoration(
          labelText: _label(e),
          errorText: _initialEvaluationDone ? _optionsNotLoaded : null,
        ),
        child: _initialEvaluationDone
            ? const SizedBox.shrink()
            : const SizedBox(height: 20, child: Center(child: LinearProgressIndicator())),
      );
    }
    return SelectField(
      model: _model(e, _asString),
      label: _labelText(e),
      options: [for (final i in items) '${(i as Map)['code'] ?? i['id']}'],
      noneOption: e.noneOption,
    );
  }

  static List<String> _asStringList(dynamic v) {
    if (v == null) return const [];
    if (v is List) return v.map((x) => x.toString()).toList();
    final s = v.toString();
    return s.isEmpty ? const [] : s.split(',').map((x) => x.trim()).toList();
  }

  static bool _asBool(dynamic v) => v == true || v?.toString().toLowerCase() == 'true';

  /// The form's actions row (renderables.md RN10, P97 A; phase 3-7): the
  /// framework's actions of the actions slot, from the form's flags (Save,
  /// then Delete), each through [_buildAction].
  List<Widget> _buildActions() => [
        for (final a in widget.form.actions) _buildAction(a),
      ].whereType<Widget>().toList();

  /// One button for an Action, the one path for every action of a form
  /// (phase 3-7): what it runs comes from its type (Save validates and saves,
  /// Delete asks first and calls [FormRendererView.onDelete]), its word from
  /// its label (else the action's own; the framework's Save keeps
  /// [FormRendererView.saveLabel], else "Submit"), its look from its style
  /// (primary raised, destructive in the destructive colour, normal flat).
  /// Test ids: the framework's `form.<form>.save` and `form.<form>.delete`,
  /// a stored Action `form.<form>.action.<code>`. Null when the action is
  /// not drawn here: a Delete without [FormRendererView.onDelete] (a new
  /// record, a form opened without a list or table), an unknown type.
  Widget? _buildAction(ActionDescription a) {
    final model = _actionModel(a);
    if (model == null) return null;
    final style = a.styleOrDefault;
    final id = a.framework
        ? 'form.$_scope.${a.type.toLowerCase()}'
        : 'form.$_scope.action.${a.key}';
    Widget button = testId(
        id,
        ActionButton(
          key: ValueKey('action.${a.key}'),
          action: model,
          kind: style == 'PRIMARY' ? ActionButtonKind.elevated : ActionButtonKind.text,
          destructive: style == 'DESTRUCTIVE',
        ));
    // the Preview runs nothing (DS3.5): a stored Action is drawn inert
    if (widget.preview) button = ExcludeFocus(child: IgnorePointer(child: button));
    return button;
  }

  ActionModel? _actionModel(ActionDescription a) {
    switch (a.type) {
      case ActionDescription.save:
        final label = a.framework ? (widget.saveLabel ?? a.label ?? 'Submit') : (a.label ?? 'Save');
        return _actionModels.putIfAbsent(a.key, () => literalAction(label, _onSubmit, icon: 'save'));
      case ActionDescription.delete:
        if (widget.onDelete == null || widget.entityId == null || widget.preview) return null;
        return _actionModels.putIfAbsent(
            a.key,
            () => ActionModel(
                  label: core.Text.literal(a.label ?? 'Delete'),
                  icon: 'delete',
                  confirmation: const core.Text.literal('Delete this record? It cannot be undone.'),
                  onRun: _onDelete,
                ));
      default:
        return null;
    }
  }

  /// The Delete action, after its confirmation (P97 A: the list's delete).
  Future<void> _onDelete() async {
    final delete = widget.onDelete;
    if (delete == null) return;
    String? error;
    try {
      error = await delete();
    } catch (e) {
      error = '$e';
    }
    if (!mounted || error == null) return;
    setState(() => _submitResult = 'Not deleted: $error');
  }

  @override
  Widget build(BuildContext context) {
    final code = widget.form.code;
    if (widget.embedded) {
      // a FormRef's child (phase 3-10): its content only, stacked
      return CoreNodeScope(node: _controller, child: _NoAnnounce(child: Form(
          key: _formKey,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _buildContent(widget.form.content)))));
    }
    // The form's "checking" marker (WG10.5) beside the scroll view, so it
    // stays in the window wherever the form is scrolled; the stack passes
    // the constraints through and clips nothing, so the form lays out and
    // paints as without it.
    return Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        _buildScrollView(),
        if (code != null) CheckingMarker(controller: _controller, formCode: code),
      ],
    );
  }

  /// Whether this view fills the window (phase 3-9): the form's height
  /// setting, on a page (the configuration panel and the Preview scroll).
  bool get _fills =>
      widget.form.fillsWindow && widget.layout == FormLayout.page && !widget.preview && _wizard == null;

  Widget _buildScrollView() {
    final panel = widget.layout == FormLayout.panel;
    if (_fills) {
      // fill window (renderables.md RN4, P12 A, P134 A): the form takes the
      // window's height (less the padding) and the editor area's width; its
      // tables and tabs share the free height; when they need more the page
      // scrolls as one (never twice)
      return LayoutBuilder(builder: (context, constraints) {
        if (!constraints.hasBoundedHeight) {
          return SingleChildScrollView(padding: const EdgeInsets.all(24), child: _formWidget(fill: false, panel: false));
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: (constraints.maxHeight - 48).clamp(0, double.infinity)),
            child: _formWidget(fill: true, panel: false),
          ),
        );
      });
    }
    final w = _wizard;
    // the designer's Preview too (formDesigner.md DS3.11, phase D3b): its
    // pane has a fixed height, so the phone layout fits
    if (w != null) {
      // a wizard (phase 3-11; it never fills the window): on a compact
      // window the buttons stay at the bottom and the fields scroll above
      // them (P136 A); on a wide one the row stays under the fields
      return LayoutBuilder(builder: (context, constraints) {
        final phone = constraints.hasBoundedHeight && constraints.maxWidth < kCompactWidth;
        if (!phone) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: _formWidget(fill: false, panel: false))),
          );
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
              child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16), child: _formWidget(fill: false, panel: false, buttons: false))),
          Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), child: _buildWizardButtons(w, phone: true)),
        ]);
      });
    }
    final form = _formWidget(fill: false, panel: panel);
    if (panel) {
      return SingleChildScrollView(padding: const EdgeInsets.all(16), child: form);
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: form,
        ),
      ),
    );
  }

  /// The form itself: header, content, buttons and result; [fill]: laid out
  /// by a [FillColumn] (the content's tables and tabs share the height, the
  /// buttons stay at the bottom).
  Widget _formWidget({required bool fill, required bool panel, bool buttons = true}) {
    final wizard = _wizard;
    final content = wizard != null
        ? [_buildWizard(wizard)]
        : (fill ? _buildFillNodes(widget.form.content.nodes) : _buildContent(widget.form.content));
    final title = _buildTitle();
    final children = <Widget>[
      if (widget.header != null) widget.header!,
      // the title slot above the content (and above a wizard's step bar)
      if (title != null) title,
      ...content,
      // without a sharing node the free height goes before the buttons
      if (fill && !content.any((w) => w is FillSlot)) const FillSlot(flex: 1, child: SizedBox.shrink()),
                if (widget.preview && wizard != null) ...[
                  // the Preview moves through the steps, without Finish (phase 3-11)
                  if (buttons) ...[
                    const SizedBox(height: 8),
                    _buildWizardButtons(wizard),
                  ],
                ] else if (widget.preview) ...[
                  // the Preview has no Save (DS3.5)
                ] else if (panel) ...[
                  // the last field's message place is most of the gap
                  // The save error or the caller's error, red above the
                  // buttons, as the hand-built panel showed it
                  if ((_submitResult ?? widget.errorText) != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: testId('form.$_scope.result', Text(_submitResult ?? widget.errorText!,
                          style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12))),
                    ),
                  Row(children: [
                    ..._buildActions(),
                    ...widget.extraActions,
                  ]),
                ] else if (wizard != null) ...[
                // the wizard's buttons instead of the form's actions (phase 3-11)
                if (buttons) ...[
                  const SizedBox(height: 8),
                  _buildWizardButtons(wizard),
                ],
                ] else ...[
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: _buildActions()),
                ],
                if (!panel && _submitResult != null) ...[
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 8),
                  // Selectable, and readable as text (a SelectableText is an
                  // empty text area for screen readers and tests on the web)
                  testId('form.$_scope.result', SelectionArea(child: Text(
                    _submitResult!,
                    style: const TextStyle(fontFamily: 'monospace'),
                  ))),
                ],
    ];
    return testId('form.$_scope', CoreNodeScope(node: _controller, child: _NoAnnounce(child: Form(
            key: _formKey,
            child: fill
                ? FillColumn(children: children)
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
          ))));
  }
}

/// An element's own form (see `_elementForms`): a Flutter [Form] without
/// the semantics node with the role "form" that [Form] adds, so the
/// semantics tree stays as with one form for the page (the test kit finds
/// a field's parts in it).
class _ElementForm extends Form {
  const _ElementForm({super.key, required super.child});

  @override
  FormState createState() => _ElementFormState();
}

class _ElementFormState extends FormState {
  @override
  Widget build(BuildContext context) {
    final built = super.build(context);
    return built is Semantics ? built.child! : built;
  }
}

/// A redraw signal for one element.
class _Redraw extends ChangeNotifier {
  void redraw() => notifyListeners();
}

/// The forms below announce no messages themselves (Flutter's form
/// announces the first message of its own fields on validate): the
/// renderer validates the page's form and the elements' own forms and
/// announces the first message of all, as one form did.
class _NoAnnounce extends StatelessWidget {
  const _NoAnnounce({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.maybeOf(context);
    if (media == null) return child;
    return MediaQuery(data: media.copyWith(supportsAnnounce: false), child: child);
  }
}

// ---------------------------------------------------------------------------
// Entity Select field (ENTITY_SELECT)
// ---------------------------------------------------------------------------

class _EntitySelectField extends StatefulWidget {
  final String label;
  final String providerCode;
  final String rendererCode;
  final int? initialValue;
  final void Function(int?) onChanged;
  final void Function(int?) onSaved;
  final void Function(String label)? onLabelChanged;
  final String? dataFormCode;
  /// The matches of a search (the data source's EntitySelectCandidates,
  /// with the form's current values).
  final Future<ListPage> Function(String term) fetchCandidates;
  final List<EntityOption>? preloadedOptions;
  /// True while the form's first evaluation is still running: the field
  /// waits for the (possibly filtered) options. When the evaluation brings
  /// none (it failed), the field shows "Options could not be loaded, try again" and no options;
  /// there is no unfiltered fallback (widgetLibrary.md WG5.4).
  final bool waitForOptions;
  /// Too many candidates to list (F9): the field searches as the user
  /// types; [currentLabel] is the text of the current value.
  final bool searchable;
  final String? currentLabel;
  final String? elementCode;

  const _EntitySelectField({
    super.key,
    required this.label,
    required this.providerCode,
    required this.rendererCode,
    this.initialValue,
    required this.onChanged,
    required this.onSaved,
    this.onLabelChanged,
    this.dataFormCode,
    required this.fetchCandidates,
    this.preloadedOptions,
    this.waitForOptions = false,
    this.searchable = false,
    this.currentLabel,
    this.elementCode,
  });

  @override
  State<_EntitySelectField> createState() => _EntitySelectFieldState();
}

/// The message of a select whose options did not come (WG5.4).
const _optionsNotLoaded = 'Options could not be loaded, try again';

class _EntitySelectFieldState extends State<_EntitySelectField> {
  List<EntityOption> _options = [];
  int? _selectedId;
  String? _selectedLabel;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedId = widget.initialValue;
    _selectedLabel = widget.currentLabel;
    if (widget.searchable) {
      _loading = false; // the matches come as the user types
    } else if (widget.preloadedOptions != null) {
      _options = widget.preloadedOptions!;
      _loading = false;
    } else if (!widget.waitForOptions) {
      _noOptions();
    }
  }

  /// The evaluation is done and brought no options for this select (it
  /// failed): an error message, no options, no unfiltered list (WG5.4).
  void _noOptions() {
    _loading = false;
    _error = widget.providerCode.isEmpty || widget.rendererCode.isEmpty
        ? 'Missing provider or renderer configuration'
        : _optionsNotLoaded;
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return InputDecorator(
        decoration: InputDecoration(
          labelText: widget.label,
  
        ),
        child: const SizedBox(
          height: 20,
          child: Center(child: LinearProgressIndicator()),
        ),
      );
    }

    if (_error != null) {
      return InputDecorator(
        decoration: InputDecoration(
          labelText: widget.label,
  
          errorText: _error,
        ),
        child: const SizedBox.shrink(),
      );
    }

    if (widget.searchable) {
      return SearchableSelectField(
        model: BoundValueModel<Map<String, dynamic>?>(
          read: () => _selectedId == null ? null : {'id': _selectedId, 'label': _selectedLabel ?? '#$_selectedId'},
          write: (v, _) {
            final id = (v?['id'] as num?)?.toInt();
            setState(() {
              _selectedId = id;
              _selectedLabel = v?['label'] as String?;
            });
            widget.onChanged(id);
            if (v != null && widget.onLabelChanged != null) widget.onLabelChanged!(v['label'] as String);
          },
        ),
        label: core.Text.literal(widget.label),
        elementCode: widget.elementCode ?? '',
        testIdBase: 'field.${widget.dataFormCode}.${widget.elementCode}',
        fetchPage: (term) async {
          final page = await widget.fetchCandidates(term);
          return (items: page.items, totalCount: page.total);
        },
      );
    }

    final items = [
      const DropdownMenuItem<int>(value: null, child: Text('(none)')),
      ..._options.map((o) => DropdownMenuItem(value: o.id, child: Text(o.label))),
    ];

    return DropdownButtonFormField<int>(
      initialValue: _options.any((o) => o.id == _selectedId) ? _selectedId : null,
      decoration: InputDecoration(
        labelText: widget.label,

      ),
      items: items,
      onChanged: (v) {
        setState(() => _selectedId = v);
        widget.onChanged(v);
        if (v != null && widget.onLabelChanged != null) {
          final match = _options.where((o) => o.id == v).firstOrNull;
          if (match != null) widget.onLabelChanged!(match.label);
        }
      },
      onSaved: (_) => widget.onSaved(_selectedId),
    );
  }
}

/// The height a table in a form that fills the window gets (phase 3-9): set
/// around the table's field by the level that shares the height.
class _FillHeight extends InheritedWidget {
  const _FillHeight({required this.height, required super.child});

  final double height;

  static double? of(BuildContext context) {
    final h = context.dependOnInheritedWidgetOfExactType<_FillHeight>()?.height;
    return h == null || !h.isFinite ? null : h;
  }

  @override
  bool updateShouldNotify(_FillHeight old) => old.height != height;
}
