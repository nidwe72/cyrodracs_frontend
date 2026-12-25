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
// later answers are dropped. Not wired into a widget yet (phase WB4a).

import 'events.dart';
import 'form_data_source.dart';
import 'notifier.dart';
import 'record_model.dart';

class FormController extends CoreNode with CoreNotifier {
  FormController({
    required this.data,
    this.entityId,
    Map<String, Object?> start = const {},
    super.parent,
    super.name,
  }) : record = RecordModel(start);

  final FormDataSource data;
  final RecordModel record;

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

  /// True once the first evaluation answered (or failed).
  bool get firstEvaluationDone => _firstEvaluationDone;

  int get checkSequence => _checkSeq;
  int get evaluateSequence => _evaluateSeq;

  bool get isDisposed => _disposed;

  /// Loads record [entityId] into the record model.
  Future<void> load() async {
    final values = await data.load(entityId);
    if (_disposed) return;
    record.reset(values ?? const {});
    notifyListeners();
  }

  /// The user changed field [key]: the record model settles, its message
  /// may show, then [ValueChanged] is emitted (WG11.3).
  void setValue(String key, Object? value) {
    final old = record[key];
    record.setValue(key, value);
    _shown.add(key);
    emit(ValueChanged(key, oldValue: old, newValue: value));
  }

  /// Runs the check with the current values. Returns the messages (also of
  /// an older call), or null when the call failed or the controller is
  /// disposed.
  Future<Map<String, String>?> check({bool showAll = false}) async {
    final seq = ++_checkSeq;
    Map<String, String> results;
    try {
      results = await data.check(record.values, entityId: entityId);
    } catch (_) {
      return null;
    }
    if (_disposed) return null;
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
  Future<void> evaluate({String? changedElement}) async {
    final seq = ++_evaluateSeq;
    Map<String, ElementEvaluation> states;
    try {
      states = await data.evaluate(record.values,
          changedElement: changedElement, entityId: entityId);
    } catch (_) {
      if (!_disposed && !_firstEvaluationDone) {
        _firstEvaluationDone = true;
        notifyListeners();
      }
      return;
    }
    if (_disposed) return;
    _firstEvaluationDone = true;
    for (final entry in states.entries) {
      if ((_evaluatedSeq[entry.key] ?? 0) > seq) continue; // a newer answer was here first
      _evaluatedSeq[entry.key] = seq;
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
  }

  /// Checks with every message shown, then saves when there is none.
  /// Returns the saved values, or null when messages block the save or
  /// the controller is disposed.
  Future<Map<String, Object?>?> save() async {
    final messages = await check(showAll: true);
    if (_disposed || (messages != null && messages.isNotEmpty)) return null;
    final saved = await data.save(record.values, entityId: entityId);
    if (_disposed) return null;
    record.reset(saved);
    notifyListeners();
    return saved;
  }

  /// Ends the controller (WG4.5: the editor stack calls it on every way
  /// out); answers that arrive later are dropped.
  void dispose() {
    _disposed = true;
  }
}
