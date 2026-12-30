// The form controller (widgetLibrary.md WG4.4, WG4.5): owns the record
// model and the data source and runs check and evaluate with today's
// sequence rules (form_renderer_view.dart _check, _evaluateForm):
//
// - check: every call is numbered; only the answer of the latest call is
//   shown (an older one is still returned to its caller, for Save).
// - evaluate: every call is numbered; an answer covers only the elements
//   its change affects, so an older answer is still applied, but never to
//   an element a newer answer has already set (LB2). A failed evaluation
//   still counts as "first evaluation done".
//
// It holds the messages, which of them are shown and "first evaluation
// done"; focus and "typing" stay in the screen (WG4.5). After dispose()
// later answers are dropped.
//
// Wired behind today's renderer in phase WB4a: the editor stack's frame
// owns the controller, so values, start values and the touched set
// outlive the form widget, which is built anew when the user comes back
// from a row's form. What a shown form adds to it lives per view
// ([beginView]/[endView]): messages, shown messages and evaluations
// start empty with each view, and the answers of calls an earlier view
// started are dropped, as when today's widget was unmounted.
//
// "Checking" (widgetLibrary.md WG10.5, phase WB5a): true while a check,
// an evaluation, a load or a save of this controller is in flight (or a
// call the screen runs through [track]), and from [beginView] until the
// view's first evaluation answered; [checksDone] counts the times it
// ended. It changes nothing a user sees; the binding draws both as a
// semantics marker the test kit waits on instead of the GraphQL operation
// names.

import 'events.dart';
import 'form_data_source.dart';
import 'list_model.dart';
import 'models/form_values.dart';
import 'notifier.dart';
import 'record_model.dart';

/// Tells its listeners that [FormController.checking] may have changed.
class CheckingSignal with CoreNotifier {}

/// Runs one form: owns its record model and data source and runs check, evaluate, load and save (WG4.4, WG4.5).
class FormController extends CoreNode with CoreNotifier {
  /// Creates a controller on [data] for record [entityId], with start values, an optional outside touched set and pending rows.
  FormController({
    required this.data,
    this.entityId,
    Map<String, Object?> start = const {},
    Set<String>? touched,
    ListModel<RecordModel>? pending,
    super.parent,
    super.name,
  })  : record = RecordModel(start, touched),
        pending = pending ?? ListModel<RecordModel>();

  /// Where the form's data comes from.
  final FormDataSource data;
  /// The record being edited: values, touched set and field states.
  final RecordModel record;

  /// Pending child rows (WG4.4): rows added in this form's tables while
  /// the record has no id, saved with it. They can only be removed.
  final ListModel<RecordModel> pending;

  /// What the form's embedded forms hold (renderables.md RN15.16 "3-10
  /// built"; phase 3-10): one entry per FormRef by its code, kept with the
  /// controller so the children's changes outlive the form widget like the
  /// values (the form view puts its FormRef models here).
  final Map<String, EmbeddedChildren> embedded = {};

  /// The keys of the fields the form may write, in form order; only these
  /// are saved, reported and compared for "unsaved changes".
  List<String> writableKeys = const [];

  /// The values of [writableKeys].
  Map<String, Object?> get writableValues => {for (final k in writableKeys) k: record[k]};

  bool _edited = false;
  bool _hasStart = false;

  /// Whether the user changed a field since the controller was made.
  bool get edited => _edited;

  /// The writable values once the user changed a field, else null (what
  /// the editor frame calls its form state).
  Map<String, Object?>? get formState => _edited ? writableValues : null;

  /// The values the form started with, once set ([startOnce]).
  Map<String, Object?>? get baseline => _hasStart ? record.startValues : null;

  /// Sets the start values the first time only (the form is built again
  /// when the user comes back from a row; its start stays).
  void startOnce(Map<String, Object?> start) {
    if (_hasStart) return;
    _hasStart = true;
    record.setStart(start);
  }

  /// Unsaved changes: pending rows, or writable values that differ from
  /// the start values (by formValuesEqual, WG4.3).
  bool get hasUnsavedChanges {
    if (pending.length > 0) return true;
    if (embedded.values.any((e) => e.hasChanges)) return true;
    final state = formState, start = baseline;
    if (state == null || start == null) return false;
    return !formValuesEqual(start, state);
  }

  int _view = 0;

  /// A form starts showing this controller: messages, shown messages and
  /// evaluations start empty, as does "first evaluation done", and the
  /// answers of calls started before are dropped. Returns the view's
  /// token for [endView].
  int beginView() {
    _view++;
    _messages.clear();
    _shown.clear();
    _evaluations.clear();
    _evaluatedSeq.clear();
    _firstEvaluationDone = false;
    _checkingChanged();
    return _view;
  }

  /// The form of view [view] is gone: answers that arrive later are
  /// dropped. Does nothing when a newer view has begun already (the new
  /// form is built before the old one is disposed).
  void endView(int view) {
    if (view == _view) _view++;
  }

  /// The record's id; null for a new record.
  Object? entityId;

  final Map<String, String> _messages = {};
  final Set<String> _shown = {};
  final Map<String, ElementEvaluation> _evaluations = {};
  final Map<String, int> _evaluatedSeq = {};
  int _checkSeq = 0;
  int _evaluateSeq = 0;
  bool _firstEvaluationDone = false;
  bool _disposed = false;

  /// Messages of the latest check answer, by element key.
  Map<String, String> get messages => Map.unmodifiable(_messages);

  /// Elements whose messages may show: the ones the user changed, and all
  /// after a check with showAll (opening a stored record, Save).
  Set<String> get shownMessages => Set.unmodifiable(_shown);

  /// The message element [key] shows now (the screen still hides it while
  /// the user types there).
  String? shownMessage(String key) => _shown.contains(key) ? _messages[key] : null;

  /// The latest evaluation answer per element.
  Map<String, ElementEvaluation> get evaluations => Map.unmodifiable(_evaluations);

  /// The latest evaluation answer of element [key] (no copy of the map).
  ElementEvaluation? evaluation(String key) => _evaluations[key];

  /// Lets the messages of [keys] show (all messages when null): Save shows
  /// every message before it checks again.
  void showMessages([Iterable<String>? keys]) => _shown.addAll(keys ?? _messages.keys);

  /// True once the first evaluation answered (or failed).
  bool get firstEvaluationDone => _firstEvaluationDone;

  int _inFlight = 0;

  /// Whether the form is checking (WG10.5): a check, evaluation, load or
  /// save of this controller, or a call run through [track], has not
  /// answered yet, or the view's first evaluation has not answered yet
  /// (a new controller counts as checking until then).
  /// A signal for tests only: nothing on the screen depends on it.
  bool get checking => _inFlight > 0 || !_firstEvaluationDone;

  /// Notifies when [checking] or [checksDone] changed; separate from the
  /// controller's own listeners, so it redraws nothing else.
  final CheckingSignal checkingSignal = CheckingSignal();

  bool _wasChecking = true;
  int _checksDone = 0;

  /// How many times [checking] went from true to false: a test that
  /// started a call waits until this number grew and [checking] is false,
  /// so a short call that ended before the screen was drawn still counts.
  int get checksDone => _checksDone;

  void _checkingChanged() {
    final now = checking;
    if (now == _wasChecking) return;
    _wasChecking = now;
    if (!now) _checksDone++;
    checkingSignal.notifyListeners();
  }

  /// Runs [call] and counts it as in flight for [checking] until it ends
  /// (the screen's Save runs its check and its save as one).
  Future<T> track<T>(Future<T> Function() call) async {
    _inFlight++;
    _checkingChanged();
    try {
      return await call();
    } finally {
      _inFlight--;
      _checkingChanged();
    }
  }

  /// The number of the latest check call.
  int get checkSequence => _checkSeq;
  /// The number of the latest evaluate call.
  int get evaluateSequence => _evaluateSeq;

  /// Whether [dispose] has been called.
  bool get isDisposed => _disposed;

  /// Loads record [entityId] into the record model.
  Future<void> load() async {
    final values = await track(() => data.load(entityId));
    if (_disposed) return;
    record.reset(values ?? const {});
    notifyListeners();
  }

  final Map<String, CoreNode> _elements = {};

  /// The node of element [key] in the event tree (WG11.2): its parent is
  /// this controller. A value change starts there; a configured reaction
  /// sends its commands there ("reload" from `reloadOnChangeOf`).
  CoreNode element(String key) =>
      _elements[key] ??= CoreNode(parent: this, name: 'element $key');

  /// The element nodes made so far, by key.
  Map<String, CoreNode> get elements => Map.unmodifiable(_elements);

  /// The user changed field [key]: the record model settles, its message
  /// may show, then [ValueChanged] is emitted on the element's node and
  /// climbs (WG11.3). With [emit] false the caller emits it later with
  /// [valueChanged], after its own steps (the renderer starts the check of
  /// a picked value first, as it always did).
  void setValue(String key, Object? value, {bool emit = true}) {
    final old = record[key];
    record.setValue(key, value);
    _shown.add(key);
    _edited = true;
    if (emit) valueChanged(key, oldValue: old, newValue: value);
  }

  /// Emits [ValueChanged] for field [key] on its element node.
  void valueChanged(String key, {Object? oldValue, Object? newValue}) =>
      element(key).emit(ValueChanged(key, oldValue: oldValue, newValue: newValue));

  /// Runs the check with the current values, or with [values] (the ones
  /// the form sends: of a new record only the touched and bound ones).
  /// Returns the messages (also of an older call), or null when the call
  /// failed, the controller is disposed or the view that started it ended.
  Future<Map<String, String>?> check({bool showAll = false, Map<String, Object?>? values}) async {
    final seq = ++_checkSeq;
    final view = _view;
    Map<String, String> results;
    try {
      results = await track(() => data.check(values ?? record.values, entityId: entityId));
    } catch (_) {
      return null;
    }
    if (_disposed || view != _view) return null;
    if (seq == _checkSeq) {
      _messages
        ..clear()
        ..addAll(results);
      if (showAll) _shown.addAll(results.keys);
      notifyListeners();
    }
    return results;
  }

  /// Runs the evaluation after a change of [changedElement] (null: all).
  /// Returns the keys whose answer was applied, or null when the call
  /// failed or its answer was dropped (disposed, view ended).
  Future<Set<String>?> evaluate({String? changedElement}) async {
    final seq = ++_evaluateSeq;
    final view = _view;
    Map<String, ElementEvaluation> states;
    try {
      states = await track(() => data.evaluate(record.values,
          changedElement: changedElement, entityId: entityId));
    } catch (_) {
      if (!_disposed && view == _view && !_firstEvaluationDone) {
        _firstEvaluationDone = true;
        notifyListeners();
        _checkingChanged();
      }
      return null;
    }
    if (_disposed || view != _view) return null;
    if (!_firstEvaluationDone) {
      _firstEvaluationDone = true;
      _checkingChanged();
    }
    final applied = <String>{};
    for (final entry in states.entries) {
      if ((_evaluatedSeq[entry.key] ?? 0) > seq) continue; // a newer answer was here first
      _evaluatedSeq[entry.key] = seq;
      applied.add(entry.key);
      final state = entry.value;
      _evaluations[entry.key] = state;
      final field = record.fieldState(entry.key);
      record.setFieldState(
          entry.key,
          field.copyWith(
              visible: state.visible, editable: state.editable ?? field.editable));
      if (state.hasValue) record.setValue(entry.key, state.value, touch: false);
    }
    notifyListeners();
    return applied;
  }

  /// Checks with every message shown, then saves when there is none.
  /// Returns the saved values, or null when messages block the save or
  /// the controller is disposed.
  Future<Map<String, Object?>?> save() async {
    final messages = await check(showAll: true);
    if (_disposed || (messages != null && messages.isNotEmpty)) return null;
    final saved = await track(() => data.save(record.values, entityId: entityId));
    if (_disposed) return null;
    record.reset(saved);
    notifyListeners();
    return saved;
  }

  /// Ends the controller (WG4.5: the editor stack calls it on every way
  /// out); answers that arrive later are dropped.
  void dispose() {
    _disposed = true;
    for (final e in embedded.values) {
      e.dispose();
    }
  }
}

/// The children of one embedded form (a FormRef, phase 3-10) as the form
/// controller keeps them: whether they changed, and their end.
abstract interface class EmbeddedChildren {
  /// New, changed or removed children not saved yet.
  bool get hasChanges;

  /// Ends the children's own controllers.
  void dispose();
}
