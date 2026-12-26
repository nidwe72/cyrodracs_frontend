// The record model (widgetLibrary.md WG4.1, WG4.3): an object with several
// fields and its change tracking in one place: start values, current
// values, the touched set (separate from dirty) and per field visible,
// editable and its message. "Unsaved changes" ([isDirty]) uses today's
// formValuesEqual. No undo (WG4.3).

import 'dart:collection';

import 'models/form_values.dart';
import 'notifier.dart';
import 'text.dart';

/// What the form shows of one field (WG4.3): visible, editable, message.
class FieldState {
  /// Whether the field is shown.
  final bool visible;
  /// Whether the field can be edited.
  final bool editable;
  /// The field's message; null when it has none.
  final Text? message;

  /// Creates a field state; visible and editable by default.
  const FieldState({this.visible = true, this.editable = true, this.message});

  /// A copy with the given parts replaced; [clearMessage] removes the message.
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

/// One record's values and change tracking (WG4.1, WG4.3).
class RecordModel with CoreNotifier {
  /// [touched]: a set owned by the caller that the model fills (a form
  /// given its touched set from outside, `dataForms.md` DF1.2); null = its
  /// own.
  RecordModel([Map<String, Object?> start = const {}, Set<String>? touched])
      : _start = Map.of(start),
        _values = Map.of(start),
        _touched = touched ?? <String>{};

  Map<String, Object?> _start;
  final Map<String, Object?> _values;
  final Set<String> _touched;
  final Map<String, FieldState> _fields = {};
  final Map<String, List<CoreListener>> _fieldListeners = {};

  /// The values the record was opened (or last saved) with.
  Map<String, Object?> get startValues => Map.unmodifiable(_start);

  /// The current values.
  Map<String, Object?> get values => Map.unmodifiable(_values);

  /// The current values as a live read-only view (no copy): it shows
  /// later changes too (a grid reads the form's values when it fetches).
  Map<String, Object?> get valuesView => UnmodifiableMapView(_values);

  /// The current value of field [key].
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
    _values
      ..clear()
      ..addAll(_start);
    _touched.clear();
    for (final key in _fieldListeners.keys.toList()) {
      _notifyField(key);
    }
    notifyListeners();
  }

  /// Replaces the current values, keeping the start values and the
  /// touched set (a form shown again for the same record: its values are
  /// filled in anew, its changes so far stay, widgetLibrary.md WG4.5).
  void replaceValues(Map<String, Object?> values) {
    final copy = Map.of(values);
    _values
      ..clear()
      ..addAll(copy);
    for (final key in _fieldListeners.keys.toList()) {
      _notifyField(key);
    }
    notifyListeners();
  }

  /// Sets the start values ("unsaved changes" compares with them) without
  /// changing the current values or the touched set: the form sets them
  /// once, after the defaults are filled in.
  void setStart(Map<String, Object?> start) {
    _start = Map.of(start);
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

  /// Removes a listener added with [addFieldListener].
  void removeFieldListener(String key, CoreListener listener) {
    final list = _fieldListeners[key];
    if (list == null) return;
    list.remove(listener);
    if (list.isEmpty) _fieldListeners.remove(key);
  }

  /// How many listeners field [key] has.
  int fieldListenerCount(String key) => _fieldListeners[key]?.length ?? 0;

  void _notifyField(String key) {
    final list = _fieldListeners[key];
    if (list == null) return;
    for (final l in List.of(list)) {
      if (list.contains(l)) l();
    }
  }
}
