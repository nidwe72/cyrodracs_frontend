import 'package:date_picker_plus/date_picker_plus.dart';
import '../widgets/filters/like_pattern.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bootstrap5/flutter_bootstrap5.dart';
import 'package:graphql/client.dart';
import 'package:trina_grid/trina_grid.dart';
import '../app_config_editor/app_config_service.dart';
import '../graphql_client.dart';
import '../models/data_form.dart';
import '../models/data_form_element.dart';
import '../models/column_filter_meta.dart';
import '../models/editor_stack.dart';
import '../models/form_values.dart';
import '../theme/app_theme.dart';
import '../widgets/filters/column_filter_input.dart';
import '../widgets/filters/debouncer.dart';
import '../widgets/filters/filter_focus.dart';
import '../widgets/filters/entity_ref_filter_input.dart';
import '../widgets/grid/column_sort.dart';
import '../widgets/grid/trina_grid_adapter.dart';
import '../widgets/grid/trina_grid_theme.dart';
import '../widgets/test_id.dart';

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

class FormRendererView extends StatefulWidget {
  final DataForm form;
  final int? entityId;
  final Map<String, dynamic>? initialValues;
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
    this.onValuesChanged,
    this.pendingChildrenByElement = const {},
    this.parentLink,
    this.onRemovePending,
    this.onBaselineReady,
    this.touched,
  });

  @override
  State<FormRendererView> createState() => _FormRendererViewState();
}

class _FormRendererViewState extends State<FormRendererView> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, dynamic> _values = {};
  final Map<String, String> _displayLabels = {}; // entity select labels for display
  final Map<String, int> _reloadCounters = {}; // per-element reload counter for forcing rebuilds
  final Map<String, ElementState> _elementStates = {}; // central element state from evaluate endpoint
  /// True once the first evaluation answered (or failed): until then entity
  /// selects wait for their (possibly filtered) options instead of loading
  /// the unfiltered list themselves.
  bool _initialEvaluationDone = false;
  String? _submitResult;

  // ── Validity (FC1, `validity.md` VR7) ──────────────────────────────
  /// Messages of the latest check answer, by element code.
  final Map<String, String> _messages = {};
  /// Elements whose messages may show: the ones the user changed, and
  /// all after the check on opening a stored record or on Save.
  final Set<String> _shown = {};
  /// Elements typed in since they last lost the focus: their own message
  /// is hidden until the focus leaves the element.
  final Set<String> _typing = {};
  /// The values the last check was sent with ("changed since last check").
  Map<String, dynamic> _checkedValues = {};
  /// Number of the latest check call; older answers are dropped.
  int _checkSeq = 0;
  /// Number of the latest evaluation call, and per element the number of
  /// the call whose answer it shows (see [_evaluateForm]).
  int _evaluateSeq = 0;
  final Map<String, int> _evaluatedSeq = {};
  bool _saving = false;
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
  /// [DataFormElement.isWritable]); only these are saved and reported.
  Map<String, dynamic> get _writableValues => {
        for (final e in widget.form.elements)
          if (e.isWritable) e.key: _values[e.key],
      };

  /// The elements the user changed (see [FormRendererView.touched]).
  late final Set<String> _touched = widget.touched ?? <String>{};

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
  void _updateValue(String key, dynamic value, {_ChangedBy? how}) {
    // Empty text is no value (bug-fix plan B2).
    if (value is String && value.trim().isEmpty) value = null;
    _values[key] = value;
    _touched.add(key);
    _shown.add(key);
    final element = widget.form.elements.where((e) => e.key == key).firstOrNull;
    if (how == _ChangedBy.pick) {
      _typing.remove(key); // a picked year counts like a picked value
      _check();
    } else if (how == _ChangedBy.step) {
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
    // Reset dependent elements that declare reloadOnChangeOf this key.
    // A read-only dependent (a dotted relay) keeps its value until the
    // evaluation answers with the new one: emptied, it would show nothing
    // in between (`expressions.md` E3.5, LB2).
    final hasDependents = widget.form.elements.any((e) => e.reloadOnChangeOf.contains(key));
    if (hasDependents) {
      for (final e in widget.form.elements) {
        if (e.reloadOnChangeOf.contains(key) && e.isWritable) {
          _values[e.key] = null;
          _touched.add(e.key); // emptied on screen, so saved empty too
          _displayLabels.remove(e.key);
        }
      }
      _evaluateForm(changedElement: key);
    }
    setState(() {});
    widget.onValuesChanged?.call(_writableValues);
  }

  /// Runs the evaluation (E3.5). Every call is numbered like the check.
  /// An answer covers only the elements affected by its change, so an
  /// older answer is still applied, but never to an element a newer
  /// answer has already set (LB2).
  Future<void> _evaluateForm({String? changedElement}) async {
    final formCode = widget.form.code;
    if (formCode == null) return;
    final seq = ++_evaluateSeq;
    try {
      final service = AppConfigService();
      final states = await service.fetchFormEvaluation(
        dataFormCode: formCode,
        entityId: widget.entityId,
        changedElement: changedElement,
        formState: _buildFormState(),
        lockedElements: _lockedSelects(),
      );
      if (!mounted) return;
      setState(() {
        _initialEvaluationDone = true;
        for (final entry in states.entries) {
          if ((_evaluatedSeq[entry.key] ?? 0) > seq) continue; // a newer answer was here first
          _evaluatedSeq[entry.key] = seq;
          _elementStates[entry.key] = entry.value;
          // Bump reload counters for elements whose options or value changed
          if (entry.value.options != null || entry.value.hasValue) {
            _reloadCounters[entry.key] = (_reloadCounters[entry.key] ?? 0) + 1;
          }
          // Read-only (dotted) elements get their value from the evaluation
          if (entry.value.hasValue) _values[entry.key] = entry.value.value;
        }
      });
    } catch (_) {
      // Evaluation errors leave the form usable; entity selects then load
      // their options themselves.
      if (mounted && !_initialEvaluationDone) setState(() => _initialEvaluationDone = true);
    }
  }

  /// The input of the check call and of the save: the writable values by
  /// element code, the record's id, the table it was opened from (only
  /// when that record has an id: a row of an unsaved parent is checked
  /// without it, VR2.3) and the pending rows.
  Map<String, dynamic> _formInput({required bool forCheck}) {
    final allPending = <Map<String, dynamic>>[
      for (final entry in widget.pendingChildrenByElement.entries)
        for (final pending in entry.value) pending.toJson(),
    ];
    final parent = widget.parentLink;
    final sendParent = parent != null && (!forCheck || parent['entityId'] != null);
    return {
      'dataFormCode': widget.form.code,
      'values': _valuesToSend,
      if (widget.entityId != null) 'entityId': widget.entityId,
      if (allPending.isNotEmpty) 'pendingChildren': allPending,
      if (sendParent) 'parent': parent,
    };
  }

  /// Runs the check call (VR3.3) with the current values. Every call is
  /// numbered; an answer that is not the latest is not shown. Returns the
  /// messages (also of an older call, for Save), or null when the call
  /// failed: then nothing is blocked (the server checks on Save anyway).
  /// [showAll]: show the messages of every element (opening, Save).
  Future<Map<String, String>?> _check({bool showAll = false}) async {
    if (widget.form.code == null || !widget.form.hasEntity) return null;
    _stepCheck.cancel(); // this check covers the latest ▲▼ clicks too
    final seq = ++_checkSeq;
    _checkedValues = Map<String, dynamic>.of(_values);
    Map<String, String> results;
    try {
      results = await AppConfigService().checkDataForm(_formInput(forCheck: true));
    } catch (_) {
      return null;
    }
    if (mounted && seq == _checkSeq) {
      setState(() {
        _messages
          ..clear()
          ..addAll(results);
        if (showAll) {
          _shown.addAll(results.keys);
          _typing.clear();
        }
      });
    }
    return results;
  }

  /// The focus left element [e]: check it if its value changed since the
  /// last check; show its message again (typing had hidden it).
  void _onElementFocusChange(DataFormElement e, bool hasFocus) {
    if (hasFocus) return;
    final wasTyping = _typing.remove(e.key);
    if (!formValueEqual(_values[e.key], _checkedValues[e.key])) {
      _check();
    } else if (wasTyping && mounted) {
      setState(() {});
    }
  }

  /// The message shown under [e], or null.
  String? _messageFor(DataFormElement e) {
    if (_typing.contains(e.key) || !_shown.contains(e.key)) return null;
    return _messages[e.key];
  }

  /// The form a GRID's rows open in (its dataFormRef, G9.6).
  String? _rowForm(DataFormElement e) => e.dataFormRef;

  /// The title of that form for "+" and breadcrumbs.
  String? _rowFormTitle(DataFormElement e) => e.rowFormLabel;

  /// Selects shown locked for a reason only the form knows: bound to the
  /// parent row. The backend adds selects that are not editable by
  /// configuration or rule itself (F8).
  List<String> _lockedSelects() => [
        for (final e in widget.form.elements)
          if (e.type == DataFormElementType.entitySelect &&
              (widget.contextBindings.containsKey(e.key) || !e.isWritable))
            e.key,
      ];

  /// A locked select as text (F8): the record's text from the evaluation,
  /// no option list. Empty while the evaluation runs and when there is no
  /// value; marked when the record does not exist.
  Widget _lockedSelectText(DataFormElement e) {
    final state = _elementStates[e.key];
    final missing = state?.missing ?? false;
    final text = missing ? '(record ${_values[e.key]} not found)' : (state?.label ?? '');
    return Padding(
      padding: EdgeInsets.zero,
      child: InputDecorator(
        decoration: InputDecoration(labelText: e.label, suffixIcon: _lockIcon(e), enabled: false),
        child: testId('field.${widget.form.code}.${e.key}.value', Text(text,
            style: TextStyle(
                color: missing ? Theme.of(context).colorScheme.error : Theme.of(context).disabledColor,
                fontSize: 16))),
      ),
    );
  }

  /// Converts _values to Map<String, String> for the backend.
  /// Uses dataBinding paths as keys (JPA field names) instead of element
  /// keys; read-only elements are left out.
  Map<String, String> _buildFormState() {
    final result = <String, String>{};
    for (final e in widget.form.elements) {
      if (!e.isWritable) continue;
      final v = _values[e.key];
      if (v == null) continue;
      result[e.bindingPath] = v is List ? v.join(',') : v.toString();
    }
    return result;
  }

  @override
  void initState() {
    super.initState();
    final initial = widget.initialValues;
    for (final e in widget.form.elements) {
      // Context-bound fields get their value from the binding, overriding initial
      if (widget.contextBindings.containsKey(e.key)) {
        _values[e.key] = widget.contextBindings[e.key];
      } else if (initial != null && initial.containsKey(e.key)) {
        _values[e.key] = initial[e.key];
      } else {
        // A new record's values come from the entity's defaults
        // (initialValues, FB2 `dataForms.md` DF1.1); a field without one is
        // empty: a checkbox or toggle shows unticked, a slider its minimum,
        // a rating no star, and they stay empty until touched (DF1.2).
        _values[e.key] = switch (e.type) {
          DataFormElementType.checkboxGroup ||
          DataFormElementType.multiSelect =>
            <String>[],
          _ => null,
        };
      }
    }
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

  @override
  void dispose() {
    for (final n in _elementFocus.values) {
      n.dispose();
    }
    _stepCheck.dispose();
    super.dispose();
  }

  /// Save (VR7.3): mandatory fields and value formats in the form, then a
  /// fresh check of every rule, then the save. A message blocks it; a
  /// failed check call does not (the server checks again).
  Future<void> _onSubmit() async {
    if (_saving) return;
    final valid = _formKey.currentState!.validate();
    setState(() {
      _typing.clear();
      _shown.addAll(_messages.keys);
    });
    if (!valid) return;
    _formKey.currentState!.save();
    if (!widget.form.hasEntity) {
      _showValues();
      return;
    }
    _saving = true;
    try {
      final messages = await _check(showAll: true);
      if (!mounted) return;
      if (messages != null && messages.isNotEmpty) {
        // Messages of elements the page does not show (hidden) go below
        // the button, so a blocked Save always says why (VE2.3).
        final shownKeys = {for (final e in widget.form.elements) if (_isElementVisible(e)) e.key};
        final elsewhere = messages.entries.where((m) => !shownKeys.contains(m.key)).toList();
        setState(() => _submitResult = elsewhere.isEmpty
            ? null
            : 'Not saved:\n${elsewhere.map((m) => "${m.key}: ${m.value}").join('\n')}');
        return;
      }
      await _persistEntity();
    } finally {
      _saving = false;
    }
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

    final body = _formInput(forCheck: false);
    try {
      final result = await graphqlClient.mutate(MutationOptions(
        document: gql(r'''
          mutation SaveFormData($input: DataFormDataInput!) {
            saveDataFormData(input: $input) {
              success error data { entityId }
            }
          }
        '''),
        variables: {'input': body},
        fetchPolicy: FetchPolicy.noCache,
      ));
      if (result.hasException) throw result.exception!;
      final saveResult = result.data!['saveDataFormData'] as Map<String, dynamic>;
      if (saveResult['success'] == true) {
        final entityId = (saveResult['data'] as Map<String, dynamic>?)?['entityId'];
        setState(() {
          _submitResult = 'Saved entity (id=$entityId)\n'
              '${filteredValues.entries.map((e) => '${e.key}: ${e.value ?? '-'}').join('\n')}';
        });
        widget.onSaved?.call();
      } else {
        setState(() => _submitResult = 'Error: ${saveResult['error'] ?? 'Unknown error'}');
      }
    } catch (e) {
      setState(() => _submitResult = 'Error: $e');
    }
  }

  /// May the user edit [e] now? [DataFormElement.isWritable], and for an
  /// element with an editability rule the rule's result for this record
  /// (locked until the evaluation answers).
  bool _canEdit(DataFormElement e) {
    if (!e.isWritable) return false;
    if (e.editabilityExpressionRef == null) return true;
    return _elementStates[e.key]?.editable ?? false;
  }

  bool _isElementVisible(DataFormElement e) {
    final state = _elementStates[e.key];
    if (state == null) return true; // no state = visible by default
    return state.visible;
  }

  /// Rows as configured (breakBefore), without the hidden elements. Rows
  /// and columns are keyed by element, so an element that appears or
  /// disappears never rebuilds the others (they keep focus and cursor).
  List<Widget> _buildRows() {
    final groups = <List<DataFormElement>>[];
    for (final e in widget.form.elements) {
      if (groups.isEmpty || e.breakBefore) groups.add([]);
      groups.last.add(e);
    }
    return [
      for (final g in groups)
        if (g.any(_isElementVisible)) _buildRow(g.first.key, g.where(_isElementVisible).toList()),
    ];
  }

  Widget _buildRow(String rowKey, List<DataFormElement> elements) {
    return KeyedSubtree(key: ValueKey('row.$rowKey'), child: FB5Row(
      classNames: 'g-3',
      children: elements
          .map((e) => FB5Col(
              key: ValueKey('col.${e.key}'),
              classNames: 'col-12 col-md-${e.cols}',
              child: testId('field.${widget.form.code}.${e.key}', _buildField(e))))
          .toList(),
    ));
  }

  /// The field label; mandatory fields are marked with " *".
  String _label(DataFormElement e) => e.mandatory ? '${e.label} *' : e.label;

  Widget _lockIcon(DataFormElement e) => testId('field.${widget.form.code}.${e.key}.locked',
      const Icon(Icons.lock, size: 16, color: Colors.grey));

  /// A read-only value as text.
  static String _displayText(dynamic v) {
    if (v == null) return '';
    if (v is List) return v.join(', ');
    if (v is double && v == v.truncateToDouble()) return v.toInt().toString();
    return v.toString();
  }

  static bool _isEmptyValue(dynamic v) =>
      v == null || (v is String && v.trim().isEmpty) || (v is List && v.isEmpty);

  /// One element: a focus wrapper around all of it (leaving it starts the
  /// check, VR7.1), the mandatory check of Save, and the message place
  /// under the field, which is always there (VR7.2). The structure is the
  /// same whatever the state, so a message never rebuilds the field.
  Widget _buildField(DataFormElement e) {
    final node = _elementFocus.putIfAbsent(
        e.key, () => FocusNode(debugLabel: 'element ${e.key}', canRequestFocus: false, skipTraversal: true));
    return Focus(
      focusNode: node,
      onFocusChange: (hasFocus) => _onElementFocusChange(e, hasFocus),
      child: FormField<Object?>(
        // Mandatory: checked in the form before saving (the server checks too).
        validator: (_) {
          if (!e.mandatory || !_canEdit(e) || widget.contextBindings.containsKey(e.key)) return null;
          return _isEmptyValue(_values[e.key]) ? '${e.label} is mandatory' : null;
        },
        builder: (state) {
          // A mandatory message goes once the field has a value
          final mandatory = state.hasError && _isEmptyValue(_values[e.key]) ? state.errorText : null;
          return _FieldMessage(
            testIdBase: 'field.${widget.form.code}.${e.key}',
            message: mandatory ?? _messageFor(e),
            child: Builder(builder: (context) => _buildFieldWidget(context, e)),
          );
        },
      ),
    );
  }

  Widget _buildFieldWidget(BuildContext context, DataFormElement e) {
    // Unknown or missing type: a visible placeholder, not a guessed field
    if (e.unknownType != null) {
      return Padding(
        padding: EdgeInsets.zero,
        child: testId('field.${widget.form.code}.${e.key}.unknownType', InputDecorator(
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
        child: testId('field.${widget.form.code}.${e.key}.brokenBinding', InputDecorator(
          decoration: InputDecoration(
            labelText: e.label,
            errorText: 'Data binding broken: ${e.bindingProblem}',
            errorMaxLines: 3,
          ),
          child: const SizedBox(height: 20),
        )),
      );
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
      return Padding(
        padding: EdgeInsets.zero,
        // Plain text, not a disabled input: readable for screen readers and tests.
        child: InputDecorator(
          decoration: InputDecoration(labelText: e.label, suffixIcon: _lockIcon(e), enabled: false),
          child: testId('field.${widget.form.code}.${e.key}.value', Text(_displayText(v),
              style: TextStyle(color: Theme.of(context).disabledColor, fontSize: 16))),
        ),
      );
    }
    final value = _values[e.key];
    return Padding(
      padding: EdgeInsets.zero,
      child: switch (e.type) {
        DataFormElementType.inputString => TextFormField(
            initialValue: value?.toString(),
            decoration: InputDecoration(labelText: _label(e)),
            onChanged: (v) => _updateValue(e.key, v),
          ),
        DataFormElementType.inputNumber => TextFormField(
            initialValue: _displayText(value),
            decoration: InputDecoration(labelText: _label(e)),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (v) => v != null && v.trim().isNotEmpty && num.tryParse(v.trim()) == null
                ? 'Not a number'
                : null,
            onChanged: (v) {
              final t = v.trim();
              _typing.add(e.key); // typing hides the field's own message
              // Invalid text keeps the last valid value; the validator reports it.
              if (t.isEmpty) {
                _updateValue(e.key, null);
              } else if (num.tryParse(t) != null) {
                _updateValue(e.key, num.parse(t));
              }
            },
          ),
        DataFormElementType.inputEmail => TextFormField(
            initialValue: value?.toString(),
            decoration: InputDecoration(labelText: _label(e)),
            keyboardType: TextInputType.emailAddress,
            onChanged: (v) => _updateValue(e.key, v),
          ),
        DataFormElementType.inputPassword => _PasswordField(
            label: _label(e),
            initialValue: value?.toString(),
            onChanged: (v) => _updateValue(e.key, v),
          ),
        DataFormElementType.textarea => TextFormField(
            initialValue: value?.toString(),
            decoration: InputDecoration(
              labelText: _label(e),
              alignLabelWithHint: true,
            ),
            maxLines: e.rows ?? 3,
            onChanged: (v) => _updateValue(e.key, v),
          ),
        DataFormElementType.select => _SelectField(
            label: _label(e),
            options: e.options,
            initialValue: value?.toString(),
            onChanged: (v) => _updateValue(e.key, v),
          ),
        DataFormElementType.multiSelect => _MultiSelectField(
            label: _label(e),
            options: e.options,
            initialValue: _asStringList(value),
            onChanged: (v) => _updateValue(e.key, v),
          ),
        DataFormElementType.checkboxGroup => _CheckboxGroupField(
            label: _label(e),
            options: e.options,
            initialValue: _asStringList(value),
            onChanged: (v) => _updateValue(e.key, v),
          ),
        DataFormElementType.radioGroup => _RadioGroupField(
            label: _label(e),
            options: e.options,
            initialValue: value?.toString(),
            onChanged: (v) => _updateValue(e.key, v),
          ),
        DataFormElementType.checkbox => _CheckboxField(
            label: _label(e),
            initialValue: _asBool(value),
            onChanged: (v) => _updateValue(e.key, v),
          ),
        DataFormElementType.toggle => _ToggleField(
            label: _label(e),
            initialValue: _asBool(value),
            onChanged: (v) => _updateValue(e.key, v),
          ),
        DataFormElementType.datePicker => _DateField(
            label: _label(e),
            initialValue: value?.toString(),
            onChanged: (v) => _updateValue(e.key, v),
          ),
        DataFormElementType.timePicker => _TimeField(
            label: _label(e),
            initialValue: value?.toString(),
            onChanged: (v) => _updateValue(e.key, v),
          ),
        DataFormElementType.dateTimePicker => _DateTimeField(
            label: _label(e),
            initialValue: value?.toString(),
            onChanged: (v) => _updateValue(e.key, v),
          ),
        DataFormElementType.dateRangePicker => _DateRangeField(
            label: _label(e),
            initialValue: value?.toString(),
            onChanged: (v) => _updateValue(e.key, v),
          ),
        DataFormElementType.slider => _SliderField(
            label: _label(e),
            min: e.min ?? 0.0,
            max: e.max ?? 100.0,
            initialValue: value is num ? value.toDouble() : double.tryParse('${value ?? ''}'),
            onChanged: (v) => _updateValue(e.key, v),
            onChangeEnd: (_) => _check(), // checked when let go (VR7.1)
          ),
        DataFormElementType.rating => _RatingField(
            label: _label(e),
            max: e.max?.toInt() ?? 5,
            initialValue: value is num ? value.toInt() : int.tryParse('${value ?? ''}') ?? 0,
            onChanged: (v) => _updateValue(e.key, v),
          ),
        DataFormElementType.datePickerYearMonth => _YearMonthField(
            label: _label(e),
            initialValue: value?.toString(),
            onChanged: (v) => _updateValue(e.key, v),
          ),
        DataFormElementType.yearPicker => _YearPickerField(
            label: _label(e),
            testIdBase: 'field.${widget.form.code}.${e.key}',
            initialValue: value is num ? value : num.tryParse('${value ?? ''}'),
            onTyped: (v) => _updateValue(e.key, v),
            onStepped: (v) => _updateValue(e.key, v, how: _ChangedBy.step),
            onPicked: (v) => _updateValue(e.key, v, how: _ChangedBy.pick),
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
            entityId: widget.entityId,
            formState: _buildFormState(),
            preloadedOptions: _elementStates[e.key]?.options,
            waitForOptions: !_initialEvaluationDone,
            searchable: _elementStates[e.key]?.searchable ?? false,
            currentLabel: _elementStates[e.key]?.label,
            elementCode: e.key,
          ),
        DataFormElementType.grid => _GridField(
            label: e.label,
            dataFormCode: widget.form.code ?? '',
            elementCode: e.key,
            entityId: widget.entityId,
            formState: _values,
            tableColumns: e.tableColumns,
            addTooltip: _rowFormTitle(e) == null ? 'Add' : 'Add ${_rowFormTitle(e)}',
            // "+" if the table names its row form and allows adding; edit
            // whenever it names one (G9.6). The parent link comes from the
            // table's parentReference (G9), not from a context binding.
            // A read-only table (not editable) has neither, nor delete (G9.8.4).
            onAddRow: widget.onGridAction != null && _rowForm(e) != null && !e.isReadOnlyGrid
                    && (e.dataFormRef == null || e.allowAdd)
                ? () {
                    final title = _rowFormTitle(e);
                    widget.onGridAction!(
                      targetDataFormRef: _rowForm(e)!,
                      childLabel: title != null ? 'New $title' : null,
                      sourceElementCode: e.key,
                      parentReference: e.parentReference,
                    );
                  }
                : null,
            onEditAction: widget.onGridAction != null && _rowForm(e) != null && !e.isReadOnlyGrid
                ? (int rowEntityId) {
                    widget.onGridAction!(
                      targetDataFormRef: _rowForm(e)!,
                      entityId: rowEntityId,
                      childLabel: _rowFormTitle(e),
                      sourceElementCode: e.key,
                      parentReference: e.parentReference,
                    );
                  }
                : null,
            onDeleteAction: widget.onGridDelete != null && !e.isReadOnlyGrid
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
            pendingRows: widget.pendingChildrenByElement[e.key] ?? const [],
            onRemovePending: widget.onRemovePending != null
                ? (int index) => widget.onRemovePending!(e.key, index)
                : null,
          ),
      },
    );
  }

  static List<String> _asStringList(dynamic v) {
    if (v == null) return const [];
    if (v is List) return v.map((x) => x.toString()).toList();
    final s = v.toString();
    return s.isEmpty ? const [] : s.split(',').map((x) => x.trim()).toList();
  }

  static bool _asBool(dynamic v) => v == true || v?.toString().toLowerCase() == 'true';

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: testId('form.${widget.form.code}', Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ..._buildRows(),
                const SizedBox(height: 8),
                testId('form.${widget.form.code}.save', ElevatedButton(onPressed: _onSubmit, child: const Text('Submit'))),
                if (_submitResult != null) ...[
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 8),
                  // Selectable, and readable as text (a SelectableText is an
                  // empty text area for screen readers and tests on the web)
                  testId('form.${widget.form.code}.result', SelectionArea(child: Text(
                    _submitResult!,
                    style: const TextStyle(fontFamily: 'monospace'),
                  ))),
                ],
              ],
            ),
          )),
        ),
      ),
    );
  }
}

/// The message place under a form element (FC1, `validity.md` VR7.2):
/// always there, empty when the value is fine, so a message appearing or
/// disappearing never rebuilds the field (it keeps focus and cursor).
/// With a message the field gets a red outline and a red label, and the
/// message stands under it (test ID `<field>.invalid`).
class _FieldMessage extends StatelessWidget {
  final String testIdBase;
  final String? message;
  final Widget child;

  const _FieldMessage({required this.testIdBase, required this.message, required this.child});

  static InputBorder _red(InputBorder? b, Color color, double width) {
    final side = BorderSide(color: color, width: width);
    return b is OutlineInputBorder ? b.copyWith(borderSide: side) : OutlineInputBorder(borderSide: side);
  }

  static ThemeData _invalid(ThemeData theme) {
    final error = theme.colorScheme.error;
    final t = theme.inputDecorationTheme;
    final labelStyle = TextStyle(color: error);
    return theme.copyWith(
      inputDecorationTheme: t.copyWith(
        border: _red(t.border, error, 1),
        enabledBorder: _red(t.enabledBorder ?? t.border, error, 1),
        focusedBorder: _red(t.focusedBorder ?? t.border, error, 2),
        labelStyle: labelStyle,
        floatingLabelStyle: labelStyle,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Theme(data: message == null ? theme : _invalid(theme), child: child),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 22),
          child: Padding(
            padding: const EdgeInsets.only(left: 12, top: 4, bottom: 2),
            child: testId('$testIdBase.invalid', Text(message ?? '',
                style: TextStyle(color: theme.colorScheme.error, fontSize: 12))),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Text-based fields
// ---------------------------------------------------------------------------

/// ISO date `yyyy-MM-dd`.
String _isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// ISO time `HH:mm`.
String _isoTime(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// `HH:mm` of an ISO time or date-time text (`10:30:00`, `2026-01-02T10:30`).
String? _timePart(String? s) {
  if (s == null || s.isEmpty) return null;
  final t = s.contains('T') ? s.split('T')[1] : s;
  return t.length >= 5 ? t.substring(0, 5) : t;
}

TimeOfDay? _parseTime(String? s) {
  final t = _timePart(s);
  if (t == null) return null;
  final parts = t.split(':');
  if (parts.length < 2) return null;
  final h = int.tryParse(parts[0]), m = int.tryParse(parts[1]);
  return h == null || m == null ? null : TimeOfDay(hour: h, minute: m);
}

class _PasswordField extends StatefulWidget {
  final String label;
  final String? initialValue;
  final void Function(String?) onChanged;

  const _PasswordField({required this.label, this.initialValue, required this.onChanged});

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: widget.initialValue,
      obscureText: _obscure,
      decoration: InputDecoration(
        labelText: widget.label,
        suffixIcon: IconButton(
          icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off, size: 18),
          onPressed: () => setState(() => _obscure = !_obscure),
        ),
      ),
      onChanged: widget.onChanged,
    );
  }
}

/// A read-only text field opened by a picker, with a clear button. Shows
/// [display] of the value; reports the ISO value on every change.
class _PickerTextField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final IconData icon;
  final VoidCallback onPick;
  final VoidCallback onClear;

  const _PickerTextField({
    required this.label,
    required this.controller,
    required this.icon,
    required this.onPick,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      readOnly: true,
      onTap: onPick,
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (controller.text.isNotEmpty)
              IconButton(icon: const Icon(Icons.clear, size: 18), onPressed: onClear),
            Icon(icon, size: 18),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}

class _DateField extends StatefulWidget {
  final String label;
  final String? initialValue;
  final void Function(String?) onChanged;

  const _DateField({required this.label, this.initialValue, required this.onChanged});

  @override
  State<_DateField> createState() => _DateFieldState();
}

class _DateFieldState extends State<_DateField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    final v = widget.initialValue ?? '';
    _controller = TextEditingController(text: v.length > 10 ? v.substring(0, 10) : v);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final picked = await showDatePickerDialog(
      context: context,
      initialDate: DateTime.tryParse(_controller.text) ?? DateTime.now(),
      minDate: DateTime(1800),
      maxDate: DateTime(2200),
    );
    if (picked != null) {
      setState(() => _controller.text = _isoDate(picked));
      widget.onChanged(_controller.text);
    }
  }

  void _clear() {
    setState(() => _controller.clear());
    widget.onChanged(null);
  }

  @override
  Widget build(BuildContext context) => _PickerTextField(
      label: widget.label, controller: _controller, icon: Icons.calendar_today,
      onPick: _pick, onClear: _clear);
}

class _YearMonthField extends StatefulWidget {
  final String label;
  final String? initialValue;
  final void Function(String?) onChanged;

  const _YearMonthField({required this.label, this.initialValue, required this.onChanged});

  @override
  State<_YearMonthField> createState() => _YearMonthFieldState();
}

class _YearMonthFieldState extends State<_YearMonthField> {
  late final TextEditingController _controller;
  static final _pattern = RegExp(r'^\d{4}-\d{2}$');

  @override
  void initState() {
    super.initState();
    final v = widget.initialValue ?? '';
    _controller = TextEditingController(text: v.length > 7 ? v.substring(0, 7) : v);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (ctx) => Dialog(
        child: SizedBox(
          width: 328,
          height: 400,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: MonthPicker(
              minDate: DateTime(1800),
              maxDate: DateTime(2200),
              onDateSelected: (value) => Navigator.pop(ctx, value),
            ),
          ),
        ),
      ),
    );
    if (picked != null) {
      setState(() {
        _controller.text =
            '${picked.year}-${picked.month.toString().padLeft(2, '0')}';
      });
      widget.onChanged(_controller.text);
    }
  }

  void _clear() {
    setState(() => _controller.clear());
    widget.onChanged(null);
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: _controller,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: 'YYYY-MM',
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_controller.text.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.clear, size: 18),
                onPressed: _clear,
              ),
            IconButton(
              icon: const Icon(Icons.calendar_today, size: 18),
              onPressed: _pick,
            ),
          ],
        ),
      ),
      validator: (v) => v != null && v.isNotEmpty && !_pattern.hasMatch(v) ? 'Use YYYY-MM' : null,
      onChanged: (v) {
        setState(() {});
        // Typed text counts once it is a complete year-month (or empty).
        if (v.isEmpty) {
          widget.onChanged(null);
        } else if (_pattern.hasMatch(v)) {
          widget.onChanged(v);
        }
      },
    );
  }
}

/// How a field's own buttons changed its value (see `_updateValue`).
enum _ChangedBy {
  /// Picked from a list or grid: checked at once.
  pick,

  /// Stepped with ▲▼: checked 300 ms after the last click.
  step,
}

/// YEAR_PICKER (FC3, `dataForms.md`): a year that can be typed, stepped
/// with ▲▼ (±1 year) or picked from a grid (📅) of the decade around the
/// value (around this year when empty), with ◀ ▶ to the previous or next
/// decade. It has no range of its own: wrong years are caught by a
/// ValidityRule (`validity.md`). Typed text that is a number counts (a
/// decimal is reported by the server); other text keeps the last value and
/// is marked "Not a number" on Save, like INPUT_NUMBER.
class _YearPickerField extends StatefulWidget {
  final String label;
  final String testIdBase;
  final num? initialValue;
  final void Function(num?) onTyped;
  final void Function(int) onStepped;
  final void Function(int) onPicked;

  const _YearPickerField({
    required this.label,
    required this.testIdBase,
    required this.initialValue,
    required this.onTyped,
    required this.onStepped,
    required this.onPicked,
  });

  @override
  State<_YearPickerField> createState() => _YearPickerFieldState();
}

class _YearPickerFieldState extends State<_YearPickerField> {
  late final TextEditingController _controller;
  final _grid = OverlayPortalController();
  final _link = LayerLink();
  final _tapGroup = Object();
  /// First year of the decade the open grid shows.
  int _decade = 0;

  @override
  void initState() {
    super.initState();
    final v = widget.initialValue;
    _controller = TextEditingController(text: v == null ? '' : _FormRendererViewState._displayText(v));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// The year in the field: the typed number (a decimal rounded down), or
  /// null when the field is empty or holds no number.
  int? get _year => num.tryParse(_controller.text.trim())?.floor();

  void _show(int year) {
    _controller.value = TextEditingValue(
        text: '$year', selection: TextSelection.collapsed(offset: '$year'.length));
  }

  void _step(int delta) {
    final year = (_year ?? DateTime.now().year) + delta;
    setState(() => _show(year));
    if (_grid.isShowing) setState(() => _decade = _decadeOf(year));
    widget.onStepped(year);
  }

  static int _decadeOf(int year) => year - year % 10;

  void _toggleGrid() {
    if (_grid.isShowing) {
      _grid.hide();
    } else {
      _decade = _decadeOf(_year ?? DateTime.now().year);
      _grid.show();
    }
    setState(() {});
  }

  void _pick(int year) {
    _grid.hide();
    setState(() => _show(year));
    widget.onPicked(year);
  }

  Widget _button(String part, IconData icon, String tooltip, VoidCallback onPressed) =>
      testId('${widget.testIdBase}.$part', IconButton(
        icon: Icon(icon, size: part == 'pick' ? 18 : 22),
        tooltip: tooltip,
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 28, minHeight: 32),
        onPressed: onPressed,
      ));

  Widget _yearGrid(BuildContext context) {
    final theme = Theme.of(context);
    final selected = _year;
    final base = widget.testIdBase;
    Widget nav(String part, String text, int delta) => testId('$base.$part', TextButton(
          onPressed: () => setState(() => _decade += delta),
          style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact, foregroundColor: theme.colorScheme.onSurface),
          child: Text(text),
        ));
    Widget yearButton(int y) {
      final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(4));
      final child = Text('$y');
      return SizedBox(
        height: 32,
        child: y == selected
            ? FilledButton(
                onPressed: () => _pick(y),
                style: FilledButton.styleFrom(padding: EdgeInsets.zero, shape: shape),
                child: child)
            : TextButton(
                onPressed: () => _pick(y),
                style: TextButton.styleFrom(
                    padding: EdgeInsets.zero, foregroundColor: theme.colorScheme.onSurface, shape: shape),
                child: child),
      );
    }

    return CompositedTransformFollower(
      link: _link,
      targetAnchor: Alignment.bottomRight,
      followerAnchor: Alignment.topRight,
      offset: const Offset(0, 4),
      child: Align(
        alignment: Alignment.topRight,
        child: TapRegion(
          groupId: _tapGroup,
          // Clicks in the grid keep the text field's focus (the element is
          // not left)
          child: TextFieldTapRegion(
            child: testId('$base.years', Material(
                elevation: 4,
                borderRadius: BorderRadius.circular(6),
                color: theme.colorScheme.surface,
                child: SizedBox(
                  width: 350,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Row(children: [
                        nav('prev', '◀ ${_decade - 10}s', -10),
                        Expanded(
                          child: testId('$base.decade', Text('$_decade – ${_decade + 9}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontWeight: FontWeight.bold))),
                        ),
                        nav('next', '${_decade + 10}s ▶', 10),
                      ]),
                      const SizedBox(height: 4),
                      // Rows of four years (no GridView: a scrollable on the
                      // web page would take the clicks of its cells)
                      for (var row = _decade; row < _decade + 10; row += 4)
                        Row(children: [
                          for (var y = row; y < row + 4; y++)
                            Expanded(
                              // Keyed by year: the web page keeps a semantics
                              // node's test ID when only the ID changes
                              key: ValueKey('year.$y'),
                              child: y >= _decade + 10
                                  ? const SizedBox()
                                  : Padding(
                                      padding: const EdgeInsets.all(2),
                                      child: testId('$base.year.$y', yearButton(y)),
                                    ),
                            ),
                        ]),
                    ]),
                  ),
                ),
              )),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final field = TextFormField(
      controller: _controller,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: widget.label,
        suffixIcon: Padding(
          padding: const EdgeInsets.only(right: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _button('up', Icons.arrow_drop_up, 'Next year', () => _step(1)),
              _button('down', Icons.arrow_drop_down, 'Previous year', () => _step(-1)),
              _button('pick', Icons.calendar_today, 'Choose a year', _toggleGrid),
            ],
          ),
        ),
      ),
      validator: (v) => v != null && v.trim().isNotEmpty && num.tryParse(v.trim()) == null
          ? 'Not a number'
          : null,
      onChanged: (v) {
        final t = v.trim();
        // Invalid text keeps the last valid value; the validator reports it.
        if (t.isEmpty) {
          widget.onTyped(null);
        } else if (num.tryParse(t) != null) {
          widget.onTyped(num.parse(t));
        }
        if (_grid.isShowing && _year != null) setState(() => _decade = _decadeOf(_year!));
      },
    );
    void close() {
      if (_grid.isShowing) setState(_grid.hide);
    }
    return OverlayPortal(
      controller: _grid,
      overlayChildBuilder: _yearGrid,
      child: CompositedTransformTarget(
        link: _link,
        // A click outside the field and its grid, or Escape, closes the grid
        child: TapRegion(
          groupId: _tapGroup,
          onTapOutside: (_) => close(),
          child: CallbackShortcuts(
            bindings: {const SingleActivator(LogicalKeyboardKey.escape): close},
            child: field,
          ),
        ),
      ),
    );
  }
}

class _TimeField extends StatefulWidget {
  final String label;
  final String? initialValue;
  final void Function(String?) onChanged;

  const _TimeField({required this.label, this.initialValue, required this.onChanged});

  @override
  State<_TimeField> createState() => _TimeFieldState();
}

class _TimeFieldState extends State<_TimeField> {
  late final TextEditingController _controller =
      TextEditingController(text: _timePart(widget.initialValue) ?? '');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final picked = await showTimePicker(
        context: context, initialTime: _parseTime(_controller.text) ?? TimeOfDay.now());
    if (picked != null && mounted) {
      // ISO HH:mm, independent of the browser's 12/24 h format
      setState(() => _controller.text = _isoTime(picked));
      widget.onChanged(_controller.text);
    }
  }

  void _clear() {
    setState(() => _controller.clear());
    widget.onChanged(null);
  }

  @override
  Widget build(BuildContext context) => _PickerTextField(
      label: widget.label, controller: _controller, icon: Icons.access_time,
      onPick: _pick, onClear: _clear);
}

class _DateTimeField extends StatefulWidget {
  final String label;
  final String? initialValue;
  final void Function(String?) onChanged;

  const _DateTimeField({required this.label, this.initialValue, required this.onChanged});

  @override
  State<_DateTimeField> createState() => _DateTimeFieldState();
}

class _DateTimeFieldState extends State<_DateTimeField> {
  /// The ISO value `yyyy-MM-ddTHH:mm`; the field shows it with a space.
  String? _iso;
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    final v = widget.initialValue;
    if (v != null && v.length >= 16) _iso = v.substring(0, 16);
    _controller = TextEditingController(text: _iso?.replaceFirst('T', ' ') ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final current = _iso != null ? DateTime.tryParse(_iso!) : null;
    final date = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
        context: context,
        initialTime: current != null ? TimeOfDay.fromDateTime(current) : TimeOfDay.now());
    if (time == null || !mounted) return;
    setState(() {
      _iso = '${_isoDate(date)}T${_isoTime(time)}';
      _controller.text = _iso!.replaceFirst('T', ' ');
    });
    widget.onChanged(_iso);
  }

  void _clear() {
    setState(() {
      _iso = null;
      _controller.clear();
    });
    widget.onChanged(null);
  }

  @override
  Widget build(BuildContext context) => _PickerTextField(
      label: widget.label, controller: _controller, icon: Icons.calendar_today,
      onPick: _pick, onClear: _clear);
}

class _DateRangeField extends StatefulWidget {
  final String label;
  final String? initialValue;
  final void Function(String?) onChanged;

  const _DateRangeField({required this.label, this.initialValue, required this.onChanged});

  @override
  State<_DateRangeField> createState() => _DateRangeFieldState();
}

class _DateRangeFieldState extends State<_DateRangeField> {
  /// ISO 8601 interval `start/end`; shown as `start – end`.
  String? _iso;
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    final v = widget.initialValue;
    if (v != null && v.contains('/')) _iso = v;
    _controller = TextEditingController(text: _iso?.replaceFirst('/', ' – ') ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      initialDateRange: DateTimeRange(
        start: DateTime.now(),
        end: DateTime.now().add(const Duration(days: 7)),
      ),
    );
    if (range != null) {
      setState(() {
        _iso = '${_isoDate(range.start)}/${_isoDate(range.end)}';
        _controller.text = _iso!.replaceFirst('/', ' – ');
      });
      widget.onChanged(_iso);
    }
  }

  void _clear() {
    setState(() {
      _iso = null;
      _controller.clear();
    });
    widget.onChanged(null);
  }

  @override
  Widget build(BuildContext context) => _PickerTextField(
      label: widget.label, controller: _controller, icon: Icons.date_range,
      onPick: _pick, onClear: _clear);
}

// ---------------------------------------------------------------------------
// Selection fields
// ---------------------------------------------------------------------------

/// SELECT: the configured options plus "(none)". A stored value that is not
/// among the options is shown as an extra, disabled entry, so it is
/// neither lost nor silently replaced.
class _SelectField extends StatelessWidget {
  final String label;
  final List<String> options;
  final String? initialValue;
  final void Function(String?) onChanged;

  const _SelectField({
    required this.label,
    required this.options,
    this.initialValue,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final unknown = initialValue != null && !options.contains(initialValue);
    return DropdownButtonFormField<String>(
      initialValue: initialValue,
      decoration: InputDecoration(labelText: label),
      items: [
        const DropdownMenuItem<String>(value: null, child: Text('(none)')),
        ...options.map((o) => DropdownMenuItem(value: o, child: Text(o))),
        if (unknown)
          DropdownMenuItem<String>(
            value: initialValue,
            enabled: false,
            child: Text('$initialValue (not in the list)',
                style: const TextStyle(fontStyle: FontStyle.italic)),
          ),
      ],
      onChanged: onChanged,
    );
  }
}

class _MultiSelectField extends StatefulWidget {
  final String label;
  final List<String> options;
  final List<String> initialValue;
  final void Function(List<String>) onChanged;

  const _MultiSelectField({
    required this.label,
    required this.options,
    this.initialValue = const [],
    required this.onChanged,
  });

  @override
  State<_MultiSelectField> createState() => _MultiSelectFieldState();
}

class _MultiSelectFieldState extends State<_MultiSelectField> {
  late final Set<String> _selected = {...widget.initialValue};

  Future<void> _open() async {
    final temp = Set<String>.from(_selected);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(widget.label),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: {...widget.options, ...temp}
                .map((o) => CheckboxListTile(
                      title: Text(o),
                      value: temp.contains(o),
                      dense: true,
                      onChanged: (v) => setDialogState(() {
                        if (v == true) {
                          temp.add(o);
                        } else {
                          temp.remove(o);
                        }
                      }),
                    ))
                .toList(),
          ),
          actions: [
            testId('dialog.cancel', TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel'))),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('OK')),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      setState(() {
        _selected.clear();
        _selected.addAll(temp);
      });
      widget.onChanged(_selected.toList());
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _open,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: widget.label,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          suffixIcon: const Icon(Icons.arrow_drop_down),
        ),
        child: Wrap(
          spacing: 4,
          runSpacing: 2,
          children: _selected.isEmpty
              ? [const SizedBox(height: 20)]
              : _selected
                  .map((s) => Chip(
                        label: Text(s, style: const TextStyle(fontSize: 12)),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                      ))
                  .toList(),
        ),
      ),
    );
  }
}

class _CheckboxGroupField extends StatefulWidget {
  final String label;
  final List<String> options;
  final List<String> initialValue;
  final void Function(List<String>) onChanged;

  const _CheckboxGroupField({
    required this.label,
    required this.options,
    this.initialValue = const [],
    required this.onChanged,
  });

  @override
  State<_CheckboxGroupField> createState() => _CheckboxGroupFieldState();
}

class _CheckboxGroupFieldState extends State<_CheckboxGroupField> {
  late final Set<String> _selected = {...widget.initialValue};

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: widget.label,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      ),
      child: Column(
        // Stored values that are no longer options stay visible.
        children: {...widget.options, ...widget.initialValue}
            .map((o) => SizedBox(
                  height: 32,
                  child: CheckboxListTile(
                    title: Text(o, style: const TextStyle(fontSize: 14)),
                    value: _selected.contains(o),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: (v) {
                      setState(() {
                        if (v == true) {
                          _selected.add(o);
                        } else {
                          _selected.remove(o);
                        }
                      });
                      widget.onChanged(_selected.toList());
                    },
                  ),
                ))
            .toList(),
      ),
    );
  }
}

class _RadioGroupField extends StatefulWidget {
  final String label;
  final List<String> options;
  final String? initialValue;
  final void Function(String?) onChanged;

  const _RadioGroupField({
    required this.label,
    required this.options,
    this.initialValue,
    required this.onChanged,
  });

  @override
  State<_RadioGroupField> createState() => _RadioGroupFieldState();
}

class _RadioGroupFieldState extends State<_RadioGroupField> {
  late String? _selected = widget.initialValue;

  @override
  Widget build(BuildContext context) {
    final options = [
      ...widget.options,
      if (widget.initialValue != null && !widget.options.contains(widget.initialValue))
        widget.initialValue!,
    ];
    return InputDecorator(
      decoration: InputDecoration(
        labelText: widget.label,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      ),
      child: RadioGroup<String>(
        groupValue: _selected,
        onChanged: (v) {
          setState(() => _selected = v);
          widget.onChanged(v);
        },
        child: Column(
          children: options
              .map((o) => SizedBox(
                    height: 32,
                    child: RadioListTile<String>(
                      title: Text(o, style: const TextStyle(fontSize: 14)),
                      value: o,
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ))
              .toList(),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Boolean fields
// ---------------------------------------------------------------------------

class _CheckboxField extends StatefulWidget {
  final String label;
  final bool initialValue;
  final void Function(bool) onChanged;

  const _CheckboxField({required this.label, this.initialValue = false, required this.onChanged});

  @override
  State<_CheckboxField> createState() => _CheckboxFieldState();
}

class _CheckboxFieldState extends State<_CheckboxField> {
  late bool _value = widget.initialValue;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: const InputDecoration(
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      ),
      child: CheckboxListTile(
        title: Text(widget.label, style: const TextStyle(fontSize: 14)),
        value: _value,
        activeColor: BootstrapTheme.of(context).colors.secondary,
        dense: true,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        onChanged: (v) {
          setState(() => _value = v ?? false);
          widget.onChanged(v ?? false);
        },
      ),
    );
  }
}

class _ToggleField extends StatefulWidget {
  final String label;
  final bool initialValue;
  final void Function(bool) onChanged;

  const _ToggleField({required this.label, this.initialValue = false, required this.onChanged});

  @override
  State<_ToggleField> createState() => _ToggleFieldState();
}

class _ToggleFieldState extends State<_ToggleField> {
  late bool _value = widget.initialValue;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: const InputDecoration(
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      ),
      child: Row(
        children: [
          Expanded(child: Text(widget.label, style: const TextStyle(fontSize: 14))),
          Switch(
            value: _value,
            activeTrackColor: BootstrapTheme.of(context).colors.secondary,
            activeThumbColor: Colors.white,
            onChanged: (v) {
              setState(() => _value = v);
              widget.onChanged(v);
            },
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Numeric / range fields
// ---------------------------------------------------------------------------

class _SliderField extends StatefulWidget {
  final String label;
  final double min;
  final double max;
  final double? initialValue;
  final void Function(double) onChanged;
  final void Function(double)? onChangeEnd;

  const _SliderField({
    required this.label,
    required this.min,
    required this.max,
    this.initialValue,
    required this.onChanged,
    this.onChangeEnd,
  });

  @override
  State<_SliderField> createState() => _SliderFieldState();
}

class _SliderFieldState extends State<_SliderField> {
  late double _value;

  @override
  void initState() {
    super.initState();
    _value = (widget.initialValue ?? widget.min).clamp(widget.min, widget.max);
  }

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: '${widget.label}: ${_value.toStringAsFixed(0)}',
        contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      ),
      child: Slider(
        value: _value,
        min: widget.min,
        max: widget.max,
        activeColor: BootstrapTheme.of(context).colors.secondary,
        divisions: (widget.max - widget.min).round().clamp(1, 1000),
        onChanged: (v) {
          setState(() => _value = v);
          widget.onChanged(v);
        },
        onChangeEnd: widget.onChangeEnd,
      ),
    );
  }
}

/// Star rating: a tap on a star sets 1..max; a tap on the current star
/// clears the rating (null, FB2 `dataForms.md` DF1.3).
class _RatingField extends StatefulWidget {
  final String label;
  final int max;
  final int initialValue;
  final void Function(int?) onChanged;

  const _RatingField({
    required this.label,
    required this.max,
    this.initialValue = 0,
    required this.onChanged,
  });

  @override
  State<_RatingField> createState() => _RatingFieldState();
}

class _RatingFieldState extends State<_RatingField> {
  late int _rating = widget.initialValue;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: widget.label,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(
          widget.max,
          (i) => GestureDetector(
            onTap: () {
              final cleared = _rating == i + 1;
              setState(() => _rating = cleared ? 0 : i + 1);
              widget.onChanged(cleared ? null : i + 1);
            },
            child: Icon(
              i < _rating ? Icons.star : Icons.star_border,
              color: BootstrapTheme.of(context).colors.secondary,
              size: 24,
            ),
          ),
        ),
      ),
    );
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
  final int? entityId;
  final Map<String, String>? formState;
  final List<EntityOption>? preloadedOptions;
  /// True while the form's first evaluation is still running: the field
  /// waits for the (possibly filtered) options instead of loading the
  /// unfiltered list.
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
    this.entityId,
    this.formState,
    this.preloadedOptions,
    this.waitForOptions = false,
    this.searchable = false,
    this.currentLabel,
    this.elementCode,
  });

  @override
  State<_EntitySelectField> createState() => _EntitySelectFieldState();
}

class _EntitySelectFieldState extends State<_EntitySelectField> {
  final _service = AppConfigService();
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
      _fetchOptions();
    }
  }

  Future<void> _fetchOptions() async {
    if (widget.providerCode.isEmpty || widget.rendererCode.isEmpty) {
      setState(() {
        _loading = false;
        _error = 'Missing provider or renderer configuration';
      });
      return;
    }
    try {
      final options = await _service.fetchEntityOptions(
          widget.providerCode, widget.rendererCode);
      if (!mounted) return;
      setState(() {
        _options = options;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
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
      return EntityRefFilterInput(
        columnKey: widget.elementCode ?? '',
        value: _selectedId == null ? null : {'id': _selectedId, 'label': _selectedLabel ?? '#$_selectedId'},
        decoration: InputDecoration(labelText: widget.label),
        testIdPrefix: 'field.${widget.dataFormCode}.${widget.elementCode}',
        fetchPage: (term) async {
          final page = await _service.fetchEntitySelectCandidates(
            dataFormCode: widget.dataFormCode ?? '',
            elementCode: widget.elementCode ?? '',
            entityId: widget.entityId,
            formState: widget.formState,
            term: term,
          );
          return (
            items: [for (final o in page.items) {'id': o.id, 'label': o.label}],
            totalCount: page.totalCount,
          );
        },
        onChanged: (v) {
          final id = (v?['id'] as num?)?.toInt();
          setState(() {
            _selectedId = id;
            _selectedLabel = v?['label'] as String?;
          });
          widget.onChanged(id);
          if (v != null && widget.onLabelChanged != null) widget.onLabelChanged!(v['label'] as String);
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

// ---------------------------------------------------------------------------
// GRID field (embedded table showing related entities)
// ---------------------------------------------------------------------------

class _GridField extends StatefulWidget {
  final String label;
  final String dataFormCode;
  final String elementCode;
  final int? entityId;
  final Map<String, dynamic> formState;
  final List<GridTableColumn> tableColumns;
  final String addTooltip;
  final VoidCallback? onAddRow;
  final void Function(int entityId)? onEditAction;
  /// Deletes a saved row at once; null on success, else the error text.
  final Future<String?> Function(int entityId)? onDeleteAction;
  final List<PendingChild> pendingRows;
  final void Function(int index)? onRemovePending;

  const _GridField({
    required this.label,
    required this.dataFormCode,
    required this.elementCode,
    this.entityId,
    required this.formState,
    required this.tableColumns,
    this.addTooltip = 'Add',
    this.onAddRow,
    this.onEditAction,
    this.onDeleteAction,
    this.pendingRows = const [],
    this.onRemovePending,
  });

  @override
  State<_GridField> createState() => _GridFieldState();
}

class _GridFieldState extends State<_GridField> {
  bool _loading = false;
  String? _error;
  // Backend baseline count: rows matching the effective filter with the
  // userFilter stripped. Drives the (N of M) row-count badge per
  // gridElement.md G1.6.9. The visible-count side of the badge reads
  // _trinaRows.length directly (embedded GRIDs fetch all rows — no
  // pagination per G1.6.8 — so totalCount and items.length agree).
  int _baselineTotal = 0;
  // Set by the first successful fetch: only the first load shows the
  // spinner in the table body; a refetch keeps the previous state
  // (G1.6.5).
  bool _firstLoadDone = false;

  // Per-column sort state (single column, replaces provider sortFields).
  String? _sortColumnKey;
  SortDirection? _sortDirection;

  // Column-filter state. Metadata fetched once on mount; controllers persist
  // across rebuilds so TextField focus is preserved during typing.
  Map<String, ColumnFilterMeta> _columnMeta = const {};
  final Map<String, dynamic> _columnFilters = {};
  final Map<String, TextEditingController> _filterControllers = {};
  // Focus nodes by the same keys, kept across remounts (G1.6.10).
  final FilterFieldFocus _filterFocus = FilterFieldFocus();
  // One debouncer per column: typing in a second column within 300 ms
  // must not cancel the first column's pending filter (bug-fix plan B2).
  final Map<String, Debouncer> _filterDebouncers = {};
  int _fetchSeq = 0;

  // TrinaGrid integration. Same pattern as `app_view.dart` ENTITY_LIST:
  // rows pushed via `rows` prop, generation key forces remount per fetch
  // (rationale documented in `app_view.dart`). Reactive header (sort glyph,
  // filter input) refreshes via the GridRebuildTrigger. Always remount
  // through [_remountGrid], which carries the filter focus across.
  List<TrinaRow> _trinaRows = const [];
  int _gridGeneration = 0;
  final GridRebuildTrigger _gridRebuildTrigger = GridRebuildTrigger();

  /// Bumps the grid key (remount, see above); the filter being typed in
  /// keeps its focus and cursor (gridElement.md G1.6.10). Call inside
  /// `setState`.
  void _remountGrid() {
    _filterFocus.beforeRemount(_filterControllers);
    _gridGeneration++;
  }

  // G7.8 — Pending-row dot-path resolution cache. Keyed by
  // pendingRowIndex → columnKey → leafId / display string. Populated lazily
  // when new pending rows appear (didUpdateWidget); dropped when pending
  // rows are removed. Filter / sort / display read via _effectiveValue and
  // _effectiveDisplay helpers.
  final Map<int, Map<String, dynamic>> _pendingDotPathValues = {};
  final Map<int, Map<String, String>> _pendingDotPathDisplays = {};
  int _dotPathFetchSeq = 0;

  @override
  void dispose() {
    for (final c in _filterControllers.values) {
      c.dispose();
    }
    _filterFocus.dispose();
    for (final d in _filterDebouncers.values) {
      d.dispose();
    }
    _gridRebuildTrigger.dispose();
    super.dispose();
  }

  /// Builds TrinaRows for pending children (un-saved entries), tagging
  /// each with metadata so the cell renderer knows to apply the
  /// pending styling (italic text, amber background, pending badge on
  /// the first cell of the first row, remove icon instead of edit/delete).
  ///
  /// Pending rows are subject to the same column-filter predicates as
  /// committed rows, evaluated client-side per columnFilters.md CF1.5.1,
  /// and reordered by the active sort per CF2.5. Dot-path column values
  /// (e.g. `author.publisher`) come from the G7.8 resolution
  /// cache populated lazily on pending-row addition. The original index
  /// is preserved on each surviving row so the "remove pending" action
  /// keeps targeting the right entry — `MapEntry.key` carries it
  /// through both filter and sort steps.
  List<TrinaRow> _buildPendingTrinaRows() {
    final fieldKeys = widget.tableColumns.map((c) => c.key).toList();
    final filtered = widget.pendingRows
        .asMap()
        .entries
        .where((entry) => _pendingMatchesFilters(entry.key, entry.value))
        .toList();
    final cmp = _comparatorForActiveSort();
    if (cmp != null) {
      filtered.sort(cmp);
    }
    return filtered.map((entry) {
      final i = entry.key;
      final pending = entry.value;
      final entityForRow = <String, dynamic>{};
      for (final key in fieldKeys) {
        entityForRow[key] = _effectiveDisplay(i, pending, key);
      }
      return buildTrinaRow(
        entity: entityForRow,
        fieldKeys: fieldKeys,
        metadata: {'pending': true, 'pendingIndex': i},
      );
    }).toList();
  }

  /// G7.8 — effective value for filter / sort: cached dot-path
  /// resolution if `columnKey` is a dot-path, else the direct field
  /// value from `pending.values`. Returns null when the cache hasn't
  /// resolved yet OR the row legitimately has no value at this key.
  dynamic _effectiveValue(int pendingIndex, PendingChild pending, String columnKey) {
    if (columnKey.contains('.')) {
      return _pendingDotPathValues[pendingIndex]?[columnKey];
    }
    return pending.values[columnKey];
  }

  /// G7.8 — effective display string for cell rendering: cached
  /// dot-path display if `columnKey` is a dot-path, else
  /// `pending.displayValues[k] ?? pending.values[k]` (direct columns
  /// already have a display string captured at child-editor save time).
  dynamic _effectiveDisplay(int pendingIndex, PendingChild pending, String columnKey) {
    if (columnKey.contains('.')) {
      return _pendingDotPathDisplays[pendingIndex]?[columnKey];
    }
    return pending.displayValues[columnKey] ?? pending.values[columnKey];
  }

  /// CF2.5 — Comparator for the currently-active sort column / direction,
  /// or null when no sort is active (rows render in insertion order).
  /// Null cell values land last under ASC, first under DESC per CF2.5.2.
  /// Dot-path column values come from the G7.8 resolution cache via
  /// [_effectiveValue]; the comparator therefore takes
  /// `MapEntry<int, PendingChild>` so it has both the index (for cache
  /// lookup) and the row.
  Comparator<MapEntry<int, PendingChild>>? _comparatorForActiveSort() {
    final colKey = _sortColumnKey;
    final dir = _sortDirection;
    if (colKey == null || dir == null) return null;
    final meta = _columnMeta[colKey];
    if (meta == null) return null;
    final ascending = dir == SortDirection.asc;
    // A related record sorts by the text it shows, like the backend does
    // with the renderer's sort fields (bug-fix plan B5), not by its id.
    final byText = meta.filterType == ColumnFilterType.entityRef;
    return (a, b) {
      final va = byText
          ? _effectiveDisplay(a.key, a.value, colKey)
          : _effectiveValue(a.key, a.value, colKey);
      final vb = byText
          ? _effectiveDisplay(b.key, b.value, colKey)
          : _effectiveValue(b.key, b.value, colKey);
      if (va == null && vb == null) return 0;
      if (va == null) return ascending ? 1 : -1;
      if (vb == null) return ascending ? -1 : 1;
      final base = _compareNonNull(va, vb, byText ? ColumnFilterType.string : meta.filterType);
      return ascending ? base : -base;
    };
  }

  /// G7.8 — fetches dot-path resolutions for the given pending rows.
  /// One batched POST that covers all (pendingRowIndex × dot-path column)
  /// combinations. Cache is updated on response; out-of-date responses
  /// (sequence-number stale) are silently discarded.
  Future<void> _fetchDotPathResolutionsForPending(List<int> pendingIndices) async {
    if (pendingIndices.isEmpty) return;
    if (widget.dataFormCode.isEmpty || widget.elementCode.isEmpty) return;

    // Identify the dot-path columns we need to resolve. We only resolve
    // columns whose key contains a dot — direct-column display values are
    // already captured at child-editor save time.
    final dotPathColumns = <Map<String, dynamic>>[];
    for (final col in widget.tableColumns) {
      if (!col.key.contains('.')) continue;
      dotPathColumns.add({
        'columnKey': col.key,
        if (col.entityRendererRef != null) 'rendererRef': col.entityRendererRef,
      });
    }
    if (dotPathColumns.isEmpty) return;

    // Build directValues from the requested pending rows. For each row,
    // include all direct-field entries with non-null IDs. The backend uses
    // the column's first-segment to pick the right entry.
    final directValues = <Map<String, dynamic>>[];
    for (final i in pendingIndices) {
      if (i >= widget.pendingRows.length) continue;
      final p = widget.pendingRows[i];
      for (final entry in p.values.entries) {
        if (entry.key.contains('.')) continue;        // skip dot-path keys
        final v = entry.value;
        if (v == null) continue;
        final n = v is num ? v.toInt() : int.tryParse(v.toString());
        if (n == null) continue;
        directValues.add({
          'pendingRowIndex': i,
          'fieldName': entry.key,
          'id': n,
        });
      }
    }
    if (directValues.isEmpty) return;

    final mySeq = ++_dotPathFetchSeq;
    try {
      final result = await graphqlClient.query(QueryOptions(
        document: gql(r'''
          query ResolveDotPathValues($input: ResolveDotPathValuesInput!) {
            resolveDotPathValues(input: $input) {
              pendingRowIndex columnKey leafId displayValue
            }
          }
        '''),
        variables: {
          'input': {
            'dataFormCode': widget.dataFormCode,
            'elementCode': widget.elementCode,
            'directValues': directValues,
            'dotPathColumns': dotPathColumns,
          },
        },
        fetchPolicy: FetchPolicy.noCache,
      ));
      if (mySeq != _dotPathFetchSeq || !mounted) return;
      if (result.hasException) {
        debugPrint('[G7.8] resolveDotPathValues failed: ${result.exception}');
        return;
      }
      final entries = (result.data!['resolveDotPathValues'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      setState(() {
        for (final e in entries) {
          final idx = (e['pendingRowIndex'] as num).toInt();
          final colKey = e['columnKey'] as String;
          final leafId = e['leafId'];
          final display = e['displayValue'] as String?;
          _pendingDotPathValues.putIfAbsent(idx, () => {})[colKey] =
              leafId is num ? leafId.toInt() : leafId;
          if (display != null) {
            _pendingDotPathDisplays.putIfAbsent(idx, () => {})[colKey] = display;
          }
        }
        _remountGrid();     // remount TrinaGrid with newly-populated cells
      });
    } catch (e, st) {
      debugPrint('[G7.8] resolveDotPathValues error: $e\n$st');
    }
  }

  /// CF2.5.1 — per-type comparator on non-null cell values, mirroring
  /// the server's ORDER BY semantics for each ColumnFilterType.
  static int _compareNonNull(
      dynamic va, dynamic vb, ColumnFilterType type) {
    switch (type) {
      case ColumnFilterType.string:
        return va
            .toString()
            .toLowerCase()
            .compareTo(vb.toString().toLowerCase());
      case ColumnFilterType.number:
      case ColumnFilterType.entityRef:
        final na = va is num ? va : num.tryParse(va.toString()) ?? 0;
        final nb = vb is num ? vb : num.tryParse(vb.toString()) ?? 0;
        return na.compareTo(nb);
      case ColumnFilterType.date:
      case ColumnFilterType.yearMonth:
      case ColumnFilterType.datetime:
        // ISO date / yearMonth strings sort lexicographically; same trick
        // the backend's ORDER BY relies on for these column types.
        return va.toString().compareTo(vb.toString());
      case ColumnFilterType.boolean:
        final ba = va is bool
            ? va
            : va.toString().toLowerCase() == 'true';
        final bb = vb is bool
            ? vb
            : vb.toString().toLowerCase() == 'true';
        if (ba == bb) return 0;
        return ba ? 1 : -1;          // false < true
      case ColumnFilterType.entityEnum:
        return va.toString().compareTo(vb.toString());
      default:
        return 0;
    }
  }

  /// True iff the pending row passes every active column filter,
  /// matching server-side predicate semantics (columnFilters.md CF1.5.1).
  /// Missing values fail the predicate (mirrors SQL's NULL-LIKE-anything
  /// → UNKNOWN → false). Dot-path column values come from the G7.8
  /// resolution cache via [_effectiveValue].
  bool _pendingMatchesFilters(int pendingIndex, PendingChild pending) {
    for (final entry in _columnFilters.entries) {
      final key = entry.key;
      final filterValue = entry.value;
      final meta = _columnMeta[key];
      if (meta == null) continue;
      final cellValue = _effectiveValue(pendingIndex, pending, key);
      if (!_cellMatchesFilter(cellValue, filterValue, meta.filterType)) {
        return false;
      }
    }
    return true;
  }

  bool _cellMatchesFilter(
      dynamic cellValue, dynamic filterValue, ColumnFilterType type) {
    switch (type) {
      case ColumnFilterType.string:
        if (filterValue is! String || filterValue.isEmpty) return true;
        if (cellValue == null) return false;
        return cellValue
            .toString()
            .toLowerCase()
            .contains(filterValue.toLowerCase());
      case ColumnFilterType.number:
        return _matchesNumberRange(cellValue, filterValue);
      case ColumnFilterType.date:
      case ColumnFilterType.yearMonth:
      case ColumnFilterType.datetime:
        return _matchesStringRange(cellValue, filterValue);
      case ColumnFilterType.boolean:
        if (filterValue is! bool) return true;
        if (cellValue == null) return false;
        if (cellValue is bool) return cellValue == filterValue;
        final s = cellValue.toString().toLowerCase();
        return (filterValue ? s == 'true' : s == 'false');
      case ColumnFilterType.entityEnum:
        if (filterValue is! String || filterValue.isEmpty) return true;
        if (cellValue == null) return false;
        return cellValue.toString() == filterValue;
      case ColumnFilterType.entityRef:
        if (filterValue is! Map || filterValue['id'] == null) return true;
        if (cellValue == null) return false;
        return cellValue.toString() == filterValue['id'].toString();
      default:
        return true;
    }
  }

  bool _matchesNumberRange(dynamic cellValue, dynamic filterValue) {
    if (filterValue is! Map) return true;
    final fromStr = filterValue['from'];
    final toStr = filterValue['to'];
    final hasFrom = fromStr is String && fromStr.isNotEmpty;
    final hasTo = toStr is String && toStr.isNotEmpty;
    if (!hasFrom && !hasTo) return true;
    if (cellValue == null) return false;
    final cellNum = cellValue is num
        ? cellValue
        : num.tryParse(cellValue.toString());
    if (cellNum == null) return false;
    if (hasFrom) {
      final from = num.tryParse(fromStr);
      if (from != null && cellNum < from) return false;
    }
    if (hasTo) {
      final to = num.tryParse(toStr);
      if (to != null && cellNum > to) return false;
    }
    return true;
  }

  bool _matchesStringRange(dynamic cellValue, dynamic filterValue) {
    // ISO date / yearMonth strings sort lexicographically — same trick
    // the backend relies on for these column types.
    if (filterValue is! Map) return true;
    final from = filterValue['from'];
    final to = filterValue['to'];
    final hasFrom = from is String && from.isNotEmpty;
    final hasTo = to is String && to.isNotEmpty;
    if (!hasFrom && !hasTo) return true;
    if (cellValue == null) return false;
    final cellStr = cellValue.toString();
    if (hasFrom && cellStr.compareTo(from) < 0) return false;
    if (hasTo && cellStr.compareTo(to) > 0) return false;
    return true;
  }

  /// Effective rows for the GRID — pending when the parent isn't saved
  /// yet, committed otherwise. Mutually exclusive in current behaviour.
  List<TrinaRow> _effectiveRows() {
    if (widget.entityId == null) {
      return _buildPendingTrinaRows();
    }
    return _trinaRows.toList();
  }

  Color _rowColor(TrinaRowColorContext ctx) {
    if (ctx.row.metadata?['pending'] == true) {
      return Colors.amber.shade50;
    }
    // Preserve zebra striping for committed rows — rowColorCallback
    // overrides TrinaGridStyleConfig.evenRowColor / oddRowColor, so we
    // re-implement the alternation here. First row (rowIdx 0) white,
    // second row tinted, matching the ENTITY_LIST surface.
    return ctx.rowIdx.isEven ? Colors.white : AppTheme.tableStripeColor;
  }

  Future<void> _confirmDelete(int rowId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete row'),
        // A saved row is deleted at once, not when the form is saved
        // (bug-fix plan B6: stays immediate, said clearly).
        content: const Text('This row is deleted from the database now, '
            'even if you leave the form without saving.'),
        actions: [
          testId('dialog.cancel', TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          )),
          testId('dialog.confirm', TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          )),
        ],
      ),
    );
    if (confirmed == true && widget.onDeleteAction != null) {
      final error = await widget.onDeleteAction!(rowId);
      if (!mounted) return;
      if (error == null) {
        _fetchData();
      } else {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
          content: testId('grid.deleteError', Text('Could not delete the row: $error')),
        ));
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _fetchColumnMeta();
    if (widget.entityId != null) {
      _fetchData();
    }
    // G7.8 — resolve dot-paths for any pending rows already present at
    // mount time (rare but possible: navigating away from the GRID and
    // back while the parent is still unsaved would re-mount with pending
    // rows already in widget.pendingRows).
    if (widget.pendingRows.isNotEmpty) {
      _fetchDotPathResolutionsForPending(
          [for (int i = 0; i < widget.pendingRows.length; i++) i]);
    }
  }

  @override
  void didUpdateWidget(_GridField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Pending rows are owned by the parent; when its list grows or shrinks
    // (Add / Remove pending), bump the generation so the keyed TrinaGrid
    // remounts with the fresh row set, AND fire the rebuild trigger so any
    // open ENTITY_REF picker dismisses (CF3.4.4 *Open-picker invalidation*
    // — pending list mutation changes the candidate set).
    final oldLen = oldWidget.pendingRows.length;
    final newLen = widget.pendingRows.length;
    if (oldLen != newLen) {
      setState(_remountGrid);
      _gridRebuildTrigger.bump();
      // G7.8 — handle the cache for added vs removed indices.
      if (newLen > oldLen) {
        // New pending rows appeared at the end (the typical case — child
        // editor save appends). Fetch dot-path resolutions for them.
        final newIndices = [for (int i = oldLen; i < newLen; i++) i];
        _fetchDotPathResolutionsForPending(newIndices);
      } else {
        // Pending row(s) removed — drop cache entries beyond the new length.
        // Indices for surviving rows stay valid (removal happens at the end
        // in current behaviour; if mid-list removal becomes possible, this
        // logic would need reconsidering).
        for (int i = newLen; i < oldLen; i++) {
          _pendingDotPathValues.remove(i);
          _pendingDotPathDisplays.remove(i);
        }
      }
    }
  }

  Future<void> _fetchColumnMeta() async {
    try {
      final result = await graphqlClient.query(QueryOptions(
        document: gql(r'''
          query ColumnFilterMetadata($scope: ColumnFilterScopeInput!) {
            columnFilterMetadata(scope: $scope) {
              columnKey filterType entityRendererRef enumValues restrictByVisibleRows
            }
          }
        '''),
        variables: {
          'scope': {
            'dataFormCode': widget.dataFormCode,
            'elementCode': widget.elementCode,
          },
        },
        fetchPolicy: FetchPolicy.noCache,
      ));
      if (result.hasException) throw result.exception!;
      final list = (result.data!['columnFilterMetadata'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      debugPrint('[columnFilterMetadata GRID] dataFormCode=${widget.dataFormCode} '
          'elementCode=${widget.elementCode} → ${list.length} entries: '
          '${list.map((m) => "${m['columnKey']}=${m['filterType']}").join(', ')}');
      debugPrint('[columnFilterMetadata GRID] frontend column keys: '
          '${widget.tableColumns.map((c) => c.key).join(", ")}');
      final next = <String, ColumnFilterMeta>{};
      for (final m in list) {
        final meta = ColumnFilterMeta.fromJson(m);
        next[meta.columnKey] = meta;
      }
      if (!mounted) return;
      setState(() => _columnMeta = next);
    } catch (e, st) {
      debugPrint('[columnFilterMetadata GRID] FAILED for '
          '${widget.dataFormCode}/${widget.elementCode}: $e\n$st');
      if (!mounted) return;
      setState(() => _columnMeta = const {});
    }
  }

  Map<String, dynamic>? _composeUserFilter() {
    final children = <Map<String, dynamic>>[];
    for (final entry in _columnFilters.entries) {
      final meta = _columnMeta[entry.key];
      if (meta == null) continue;
      final value = entry.value;
      switch (meta.filterType) {
        case ColumnFilterType.string:
          if (value is String && value.isNotEmpty) {
            children.add({
              'type': 'COMPARISON',
              'field': entry.key,
              'operator': 'LIKE',
              'value': likeContains(value),
            });
          }
          break;
        case ColumnFilterType.number:
        case ColumnFilterType.date:
        case ColumnFilterType.yearMonth:
        case ColumnFilterType.datetime:
          if (value is Map) {
            final from = value['from'];
            final to = value['to'];
            if (from is String && from.isNotEmpty) {
              children.add({
                'type': 'COMPARISON',
                'field': entry.key,
                'operator': 'GREATER_THAN_OR_EQUAL',
                'value': from,
              });
            }
            if (to is String && to.isNotEmpty) {
              children.add({
                'type': 'COMPARISON',
                'field': entry.key,
                'operator': 'LESS_THAN_OR_EQUAL',
                'value': to,
              });
            }
          }
          break;
        case ColumnFilterType.boolean:
          if (value is bool) {
            children.add({
              'type': 'COMPARISON',
              'field': entry.key,
              'operator': 'EQUALS',
              'value': value ? 'true' : 'false',
            });
          }
          break;
        case ColumnFilterType.entityEnum:
          if (value is String && value.isNotEmpty) {
            children.add({
              'type': 'COMPARISON',
              'field': entry.key,
              'operator': 'EQUALS',
              'value': value,
            });
          }
          break;
        case ColumnFilterType.entityRef:
          if (value is Map && value['id'] != null) {
            children.add({
              'type': 'COMPARISON',
              'field': '${entry.key}.id',
              'operator': 'EQUALS',
              'value': value['id'].toString(),
            });
          }
          break;
        default:
          break;
      }
    }
    if (children.isEmpty) return null;
    return {'type': 'AND_GROUP', 'children': children};
  }

  bool get _hasActiveFilters => _columnFilters.values.any((v) {
        if (v is String) return v.isNotEmpty;
        return v != null;
      });

  void _onColumnFilterChanged(String columnKey, dynamic value) {
    setState(() {
      if (value == null || (value is String && value.isEmpty)) {
        _columnFilters.remove(columnKey);
      } else {
        _columnFilters[columnKey] = value;
      }
    });
    _gridRebuildTrigger.bump();
    _refreshAfterFilterOrSortChange();
  }

  void _clearColumnFilters() {
    if (_columnFilters.isEmpty) return;
    for (final controller in _filterControllers.values) {
      controller.clear();
    }
    setState(() {
      _columnFilters.clear();
    });
    _gridRebuildTrigger.bump();
    _refreshAfterFilterOrSortChange();
  }

  /// In edit mode, refetch from the backend (the userFilter / userSort just
  /// changed). In create-new mode there is no backend query (entityId is
  /// null and the GraphQL schema rejects null entityId); just bump the
  /// generation so the keyed TrinaGrid remounts with the freshly-filtered
  /// pending rows from `_effectiveRows()`. Per columnFilters.md CF1.5.1 the
  /// pending-row filter is purely client-side — no round-trip needed.
  void _refreshAfterFilterOrSortChange() {
    if (widget.entityId != null) {
      _fetchData();
    } else {
      setState(_remountGrid);
    }
  }

  TextEditingController _ensureController(String columnKey, [String subkey = '']) {
    return _filterControllers.putIfAbsent(
        '$columnKey:$subkey', () => TextEditingController());
  }

  Widget? _buildFilterInputFor(GridTableColumn col) {
    final meta = _columnMeta[col.key];
    if (meta == null) return null;
    final input = buildColumnFilterInput(
      meta: meta,
      currentValue: _columnFilters[col.key],
      acquireController: (subkey) => _ensureController(col.key, subkey),
      acquireFocusNode: (subkey) => _filterFocus.node('${col.key}:$subkey'),
      debouncer: _filterDebouncers.putIfAbsent(col.key, Debouncer.new),
      onChanged: _onColumnFilterChanged,
      dataFormCode: widget.dataFormCode,
      elementCode: widget.elementCode,
      // CF3.4.3 — pass user-filter tree, parent editor entity, and the
      // dismiss trigger so the picker can run the inner DISTINCT correctly
      // and close on other-column filter changes.
      userFilter: _composeUserFilter(),
      editorEntityId: widget.entityId,
      dismissTrigger: _gridRebuildTrigger,
      // CF3.4.4 — pending rows' direct ENTITY_REF field values augment
      // the picker's candidate set in create-new mode. Computed once
      // per build, reused across all pickers on this GRID.
      pendingRowDirectValues: _pendingRowDirectValues(),
      // CF3.4.6 — pending rows' direct ENUM field values augment the
      // dropdown options in create-new mode.
      pendingRowEnumValues: _pendingRowEnumValues(),
    );
    return input == null
        ? null
        : testId('filter.${widget.dataFormCode}.${widget.elementCode}.${col.key}', input);
  }

  /// CF3.4.4 — collects, for each direct ENTITY_REF column on the row
  /// entity, the IDs the pending rows reference at that field. Drops
  /// nulls, dedupes locally. Returns an empty list when no pending rows
  /// or no direct ENTITY_REF columns exist; the picker treats null/empty
  /// the same way (no augmentation).
  List<Map<String, dynamic>> _pendingRowDirectValues() {
    if (widget.pendingRows.isEmpty) return const [];
    final result = <Map<String, dynamic>>[];
    for (final entry in _columnMeta.entries) {
      final key = entry.key;
      if (entry.value.filterType != ColumnFilterType.entityRef) continue;
      // Dot-path column keys are handled by the backend (it walks the
      // remainder over the first-segment target type) — we only send
      // direct field values here.
      if (key.contains('.')) continue;
      final ids = <int>{};
      for (final p in widget.pendingRows) {
        final v = p.values[key];
        if (v == null) continue;
        final n = v is num ? v.toInt() : int.tryParse(v.toString());
        if (n != null) ids.add(n);
      }
      if (ids.isNotEmpty) {
        result.add({'fieldName': key, 'ids': ids.toList()});
      }
    }
    return result;
  }

  /// CF3.4.6 — collects, for each direct ENUM column on the row entity,
  /// the constant names the pending rows carry at that field. Drops nulls,
  /// dedupes locally. Returns an empty list when no pending rows or no
  /// direct ENUM columns exist; the backend treats null/empty the same
  /// way (no augmentation).
  List<Map<String, dynamic>> _pendingRowEnumValues() {
    if (widget.pendingRows.isEmpty) return const [];
    final result = <Map<String, dynamic>>[];
    for (final entry in _columnMeta.entries) {
      final key = entry.key;
      if (entry.value.filterType != ColumnFilterType.entityEnum) continue;
      // Dot-path enum columns are not augmented by pending direct fields.
      if (key.contains('.')) continue;
      final values = <String>{};
      for (final p in widget.pendingRows) {
        final v = p.values[key];
        if (v == null) continue;
        values.add(v.toString());
      }
      if (values.isNotEmpty) {
        result.add({'fieldName': key, 'values': values.toList()});
      }
    }
    return result;
  }

  bool get _anyColumnFilterable {
    for (final c in widget.tableColumns) {
      if (_buildFilterInputFor(c) != null) return true;
    }
    return false;
  }

  /// Builds the full column list for the GRID:
  /// `[edit-action?, ...data, delete-action?]`. Only present when the
  /// corresponding handler is configured. Pending rows render the
  /// "remove" (×) icon in the delete column and a "pending" badge on
  /// the first cell of the first pending data column.
  List<TrinaColumn> _buildAllTrinaColumns() {
    final cols = <TrinaColumn>[];
    final hasEdit = widget.onEditAction != null;
    final hasDelete = widget.onDeleteAction != null;
    final hasRemove = widget.onRemovePending != null;
    final hasTrailing = hasDelete || hasRemove;

    if (hasEdit) {
      cols.add(buildTrinaActionColumn(
        field: '__edit',
        width: 40,
        cellRenderer: (ctx) {
          final entity = entityFromRow(ctx.row);
          final isPending = ctx.row.metadata?['pending'] == true;
          if (isPending) return const SizedBox.shrink();
          final rowId = (entity?['id'] as num?)?.toInt();
          if (rowId == null) return const SizedBox.shrink();
          return testId('grid.${widget.dataFormCode}.${widget.elementCode}.row.$rowId.edit', Center(
            child: AppTheme.actionIcon(
              icon: Icons.edit, tooltip: 'Edit',
              onTap: () => widget.onEditAction!(rowId),
            ),
          ));
        },
      ));
    }

    for (var i = 0; i < widget.tableColumns.length; i++) {
      final col = widget.tableColumns[i];
      final isFirstDataColumn = i == 0;
      final isLastDataColumn = i == widget.tableColumns.length - 1;
      cols.add(buildTrinaColumn(
        columnKey: col.key,
        header: col.header,
        rebuildOn: _gridRebuildTrigger,
        getIsSortActive: () => _sortColumnKey == col.key,
        getSortDirection: () =>
            _sortColumnKey == col.key ? _sortDirection : null,
        onSortToggle: _onSortToggle,
        buildFilterInput: () => _buildFilterInputFor(col),
        enableResize: !(isLastDataColumn && hasTrailing),
        cellRenderer: _dataCellRenderer(col, isFirstDataColumn: isFirstDataColumn),
        testIdScope: '${widget.dataFormCode}.${widget.elementCode}',
        widthScope: '${widget.dataFormCode}.${widget.elementCode}',
      ));
    }

    if (hasTrailing) {
      cols.add(buildTrinaActionColumn(
        field: '__delete',
        width: 40,
        cellRenderer: (ctx) {
          final entity = entityFromRow(ctx.row);
          final isPending = ctx.row.metadata?['pending'] == true;
          if (isPending) {
            if (!hasRemove) return const SizedBox.shrink();
            final pendingIndex = ctx.row.metadata!['pendingIndex'] as int;
            return testId('grid.${widget.dataFormCode}.${widget.elementCode}.pending.$pendingIndex.remove', Center(
              child: AppTheme.actionIcon(
                icon: Icons.close,
                tooltip: 'Remove',
                onTap: () => widget.onRemovePending!(pendingIndex),
              ),
            ));
          }
          if (!hasDelete) return const SizedBox.shrink();
          final rowId = (entity?['id'] as num?)?.toInt();
          if (rowId == null) return const SizedBox.shrink();
          return testId('grid.${widget.dataFormCode}.${widget.elementCode}.row.$rowId.delete', Center(
            child: AppTheme.actionIcon(
              icon: Icons.delete, tooltip: 'Delete',
              onTap: () => _confirmDelete(rowId),
            ),
          ));
        },
      ));
    }

    return cols;
  }

  TrinaColumnRenderer _dataCellRenderer(
    GridTableColumn col, {
    required bool isFirstDataColumn,
  }) {
    return (ctx) {
      final entity = entityFromRow(ctx.row);
      final isPending = ctx.row.metadata?['pending'] == true;
      final text = cellDisplayText(entity?[col.key]);
      final showBadge = isPending && ctx.rowIdx == 0 && isFirstDataColumn;
      final rowKey = isPending
          ? 'pending.${ctx.row.metadata?['pendingIndex']}'
          : 'row.${entity?['id']}';
      Widget withId(Widget w) => testId('grid.${widget.dataFormCode}.${widget.elementCode}.$rowKey.${col.key}', w);

      Widget textCell() => Tooltip(
            message: text,
            waitDuration: const Duration(milliseconds: 600),
            child: Text(
              text,
              style: isPending
                  ? const TextStyle(fontStyle: FontStyle.italic)
                  : null,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          );

      if (showBadge) {
        return withId(Row(children: [
          Flexible(child: textCell()),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: Colors.amber.shade200,
              borderRadius: BorderRadius.circular(3),
            ),
            child: const Text('pending', style: TextStyle(fontSize: 10)),
          ),
        ]));
      }
      return withId(Align(
        alignment: AlignmentDirectional.centerStart,
        child: textCell(),
      ));
    };
  }

  void _onSortToggle(String columnKey) {
    final isActive = _sortColumnKey == columnKey;
    final next = cycleSortDirection(_sortDirection, isActive: isActive);
    setState(() {
      _sortColumnKey = next == null ? null : columnKey;
      _sortDirection = next;
    });
    _gridRebuildTrigger.bump();
    _refreshAfterFilterOrSortChange();
  }

  Future<void> _fetchData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final mySeq = ++_fetchSeq;

    // Build formState as Map<String, String> for the backend
    final formStateStrings = <String, String>{};
    for (final entry in widget.formState.entries) {
      if (entry.value != null) {
        formStateStrings[entry.key] = entry.value.toString();
      }
    }

    try {
      final formStateEntries = formStateStrings.entries
          .map((e) => {'key': e.key, 'value': e.value})
          .toList();
      final List<Map<String, String>>? userSort =
          (_sortColumnKey != null && _sortDirection != null)
              ? [{'field': _sortColumnKey!, 'direction': _sortDirection!.wireValue}]
              : null;
      final userFilter = _composeUserFilter();
      // Embedded GRIDs omit `size` so the backend treats it as "all rows"
      // (gridElement.md G1.6.4). `baselineTotal` is the unfiltered count
      // used by the (N of M) row-count badge per G1.6.9.
      final result = await graphqlClient.query(QueryOptions(
        document: gql(r'''
          query GridData($input: GridDataInput!) {
            gridData(input: $input) {
              items totalCount baselineTotal
            }
          }
        '''),
        variables: {
          'input': {
            'dataFormCode': widget.dataFormCode,
            'elementCode': widget.elementCode,
            'entityId': widget.entityId,
            'formState': formStateEntries,
            if (userSort != null) 'userSort': userSort,
            if (userFilter != null) 'userFilter': userFilter,
          },
        },
        fetchPolicy: FetchPolicy.noCache,
      ));
      if (mySeq != _fetchSeq || !mounted) return;
      if (result.hasException) throw result.exception!;
      final data = result.data!['gridData'] as Map<String, dynamic>;
      final items = (data['items'] as List<dynamic>).cast<Map<String, dynamic>>();
      final fieldKeys = widget.tableColumns.map((c) => c.key).toList();
      setState(() {
        _trinaRows = items
            .map((e) => buildTrinaRow(entity: e, fieldKeys: fieldKeys))
            .toList();
        _remountGrid();
        _baselineTotal = (data['baselineTotal'] as num?)?.toInt() ?? items.length;
        _loading = false;
        _firstLoadDone = true;
      });
    } catch (e) {
      if (mySeq != _fetchSeq || !mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final borderColor = Theme.of(context).inputDecorationTheme.border
        is OutlineInputBorder
        ? (Theme.of(context).inputDecorationTheme.border as OutlineInputBorder)
            .borderSide.color
        : Colors.grey;
    // 30 % lighter than the form-input border so the in-table separator
    // recedes a bit relative to the GRID's outer border.
    final separatorColor =
        Color.lerp(borderColor, Colors.white, 0.3) ?? borderColor;

    return SizedBox(
      width: double.infinity,
      // GRIDs use the same border colour as the form inputs around them
      // for visual consistency inside a DataForm editor.
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(color: borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Panel header
            Container(
              width: double.infinity,
              padding: AppTheme.panelHeaderPadding,
              decoration: const BoxDecoration(
                color: AppTheme.panelHeaderBackground,
              ),
              child: Row(
                children: [
                  Text(widget.label, style: AppTheme.panelHeaderTitle),
                  if (_rowCountBadge() != null) ...[
                    const SizedBox(width: AppTheme.spacingSm),
                    Text(
                      _rowCountBadge()!,
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                    ),
                  ],
                  const Spacer(),
                  if (widget.onAddRow != null)
                    testId('grid.${widget.dataFormCode}.${widget.elementCode}.add', IconButton(
                      icon: const Icon(Icons.add, size: AppTheme.iconSize),
                      tooltip: widget.addTooltip,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: widget.onAddRow,
                    ), keyed: true),
                  if (widget.onAddRow != null)
                    const SizedBox(width: AppTheme.spacingSm),
                  // Clear-filters is available whenever the GRID has any
                  // filterable columns (independent of entityId), because
                  // pending rows are filtered client-side too per
                  // columnFilters.md CF1.5.1.
                  if (_anyColumnFilterable)
                    testId('grid.${widget.dataFormCode}.${widget.elementCode}.clearFilters', IconButton(
                      icon: const Icon(Icons.filter_alt_off, size: AppTheme.iconSize),
                      tooltip: 'Clear filters',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: _hasActiveFilters ? _clearColumnFilters : null,
                    ), keyed: true),
                  if (_anyColumnFilterable)
                    const SizedBox(width: AppTheme.spacingSm),
                  // Reload icon swaps for a same-sized spinner during any
                  // refetch so users see "we're working" without the table
                  // flickering away (gridElement.md G1.6.5 — Option A).
                  if (widget.entityId != null)
                    testId('grid.${widget.dataFormCode}.${widget.elementCode}.reload', IconButton(
                      icon: _loading
                          ? const SizedBox(
                              width: AppTheme.iconSize,
                              height: AppTheme.iconSize,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh, size: AppTheme.iconSize),
                      tooltip: 'Reload',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: _loading ? null : _fetchData,
                    ), keyed: true),
                ],
              ),
            ),
          Container(height: 1, color: separatorColor),
          // Errors replace the grid (rare, recoverable via Retry).
          // Otherwise the GRID always renders — loading is signalled by
          // the toolbar Reload→spinner swap (G1.6.5 / Option A); the
          // empty-state message and the first-load spinner both render
          // inside TrinaGrid's noRowsWidget at the same single-row
          // height (G1.6.8).
          if (widget.entityId != null && _error != null)
            Padding(
              padding: const EdgeInsets.all(AppTheme.spacingMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Error: $_error', style: const TextStyle(color: Colors.red)),
                  const SizedBox(height: AppTheme.spacingSm),
                  TextButton(onPressed: _fetchData, child: const Text('Retry')),
                ],
              ),
            )
          else
            // Sized host: TrinaGrid is a virtualised list and needs a
            // bounded parent. Height tracks the actual rendered row
            // count (gridElement.md G1.6.8); rowCount==0 reserves one
            // row for the empty/first-load state.
            SizedBox(
              height: computeGridBodyHeight(
                rowCount: _effectiveRows().length,
                headerHeight: _anyColumnFilterable
                    ? kTrinaColumnHeightWithFilter
                    : kTrinaColumnHeightNoFilter,
              ),
              width: double.infinity,
              child: testId('grid.${widget.dataFormCode}.${widget.elementCode}', TrinaGrid(
                key: ValueKey(
                    'grid:${widget.dataFormCode}:${widget.elementCode}:$_gridGeneration'),
                columns: _buildAllTrinaColumns(),
                rows: _effectiveRows(),
                rowColorCallback: _rowColor,
                configuration: trinaGridConfigForApp(
                  columnHeight: _anyColumnFilterable
                      ? kTrinaColumnHeightWithFilter
                      : kTrinaColumnHeightNoFilter,
                ),
                // First-load: rows haven't arrived yet, no pending rows
                // either → centred spinner sized to fit one row.
                // Steady-state empty: contextual "no entries" message, also
                // while a refetch runs (G1.6.5: the toolbar shows the
                // spinner). Swapping it for the spinner on every refetch
                // changed the grid's semantics tree, the browser moved the
                // focused filter input and took its focus (G1.6.10).
                noRowsWidget: _loading && !_firstLoadDone && _effectiveRows().isEmpty
                    ? const Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : Padding(
                        padding: const EdgeInsets.all(AppTheme.spacingMd),
                        child: Text(
                          widget.entityId == null
                              ? 'No entries yet. Use + to add.'
                              : 'No entries.',
                          style: const TextStyle(color: Colors.grey),
                        ),
                      ),
              )),
            ),
        ],
      ),
      ),
    );
  }

  /// Row-count badge per gridElement.md G1.6.9.
  /// `N = visibleCommitted + visiblePending`,
  /// `M = totalCommitted   + totalPending`. Returns null when both are
  /// zero (the empty-state message owns the slot).
  String? _rowCountBadge() {
    final visibleCommitted = widget.entityId == null ? 0 : _trinaRows.length;
    final totalCommitted = widget.entityId == null ? 0 : _baselineTotal;
    final visiblePending =
        widget.entityId == null ? _effectiveRows().length : 0;
    final totalPending =
        widget.entityId == null ? widget.pendingRows.length : 0;
    final n = visibleCommitted + visiblePending;
    final m = totalCommitted + totalPending;
    if (n == 0 && m == 0) return null;
    return n == m ? '($n)' : '($n of $m)';
  }
}
