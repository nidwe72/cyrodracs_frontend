// The record model (widgetLibrary.md WG4.1, WG4.3): an object with several
// fields and its change tracking in one place: start values, current
// values, the touched set (separate from dirty) and per field visible,
// editable and its message. "Unsaved changes" ([isDirty]) uses today's
// formValuesEqual. No undo (WG4.3).

import 'models/form_values.dart';
import 'notifier.dart';
import 'text.dart';

/// What the form shows of one field (WG4.3): visible, editable, message.
class FieldState {
  final bool visible;
  final bool editable;
  final Text? message;

  const FieldState({this.visible = true, this.editable = true, this.message});

  FieldState copyWith({bool? visible, bool? editable, Text? message, bool clearMessage = false}) =>
      FieldState(
        visible: visible ?? this.visible,
        editable: editable ?? this.editable,
        message: clearMessage ? null : (message ?? this.message),
      );

  @override
  bool operator ==(Object other) =>
      other is FieldState &&
      other.visible == visible &&
      other.editable == editable &&
      other.message == message;

  @override
  int get hashCode => Object.hash(visible, editable, message);
}

class RecordModel with CoreNotifier {
  RecordModel([Map<String, Object?> start = const {}])
      : _start = Map.of(start),
        _values = Map.of(start);

  Map<String, Object?> _start;
  Map<String, Object?> _values;
  final Set<String> _touched = {};
  final Map<String, FieldState> _fields = {};
  final Map<String, List<CoreListener>> _fieldListeners = {};

  /// The values the record was opened (or last saved) with.
  Map<String, Object?> get startValues => Map.unmodifiable(_start);

  /// The current values.
  Map<String, Object?> get values => Map.unmodifiable(_values);

  Object? operator [](String key) => _values[key];

  /// The fields the user changed (WG4.3; a new record sends only these,
  /// `dataForms.md` DF1.2). A field changed back to its start value stays
  /// touched; [isDirty] is false again.
  Set<String> get touched => Set.unmodifiable(_touched);

  /// Unsaved changes: the current values differ from the start values by
  /// [formValuesEqual] (WG4.3).
  bool get isDirty => !formValuesEqual(_start, _values);

  /// Whether field [key] differs from its start value.
  bool isFieldDirty(String key) => !formValueEqual(_start[key], _values[key]);

  /// Sets field [key]. [touch] false for values that do not come from the
  /// user (an evaluation filling a dotted field): the field is not marked
  /// touched.
  void setValue(String key, Object? value, {bool touch = true}) {
    final changed = !_values.containsKey(key) || _values[key] != value;
    if (touch) _touched.add(key);
    if (!changed) return;
    _values[key] = value;
    _notifyField(key);
    notifyListeners();
  }

  /// Marks [key] touched without changing its value (a field emptied on
  /// screen is saved empty too).
  void touch(String key) => _touched.add(key);

  /// Starts over from [start]: current values = start values, nothing
  /// touched (opening a record, after Save).
  void reset(Map<String, Object?> start) {
    _start = Map.of(start);
    _values = Map.of(start);
    _touched.clear();
    for (final key in _fieldListeners.keys.toList()) {
      _notifyField(key);
    }
    notifyListeners();
  }

  /// What the form shows of field [key].
  FieldState fieldState(String key) => _fields[key] ?? const FieldState();

  /// Changes what the form shows of field [key]; notifies only on a change.
  void setFieldState(String key, FieldState state) {
    if (fieldState(key) == state) return;
    _fields[key] = state;
    _notifyField(key);
    notifyListeners();
  }

  /// Listeners of one field only, so a keystroke redraws only the changed
  /// field (budget WG9.4).
  void addFieldListener(String key, CoreListener listener) =>
      (_fieldListeners[key] ??= []).add(listener);

  void removeFieldListener(String key, CoreListener listener) {
    final list = _fieldListeners[key];
    if (list == null) return;
    list.remove(listener);
    if (list.isEmpty) _fieldListeners.remove(key);
  }

  int fieldListenerCount(String key) => _fieldListeners[key]?.length ?? 0;

  void _notifyField(String key) {
    final list = _fieldListeners[key];
    if (list == null) return;
    for (final l in List.of(list)) {
      if (list.contains(l)) l();
    }
  }
}
