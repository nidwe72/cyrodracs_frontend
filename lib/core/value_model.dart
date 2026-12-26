// The value model (widgetLibrary.md WG4.1): one value, a read-only flag and
// a message.

import 'notifier.dart';
import 'text.dart';

/// One value with a read-only flag and a message (WG4.1).
class ValueModel<T> with CoreNotifier {
  /// Creates a value model holding [value], optionally read-only and with a [message].
  ValueModel(T value, {bool readOnly = false, Text? message})
      : _value = value,
        _readOnly = readOnly,
        _message = message;

  T _value;
  bool _readOnly;
  Text? _message;

  /// The value; setting a different one notifies the listeners.
  T get value => _value;
  set value(T v) {
    if (v == _value) return;
    _value = v;
    notifyListeners();
  }

  /// Whether the value is read-only; a change notifies the listeners.
  bool get readOnly => _readOnly;
  set readOnly(bool v) {
    if (v == _readOnly) return;
    _readOnly = v;
    notifyListeners();
  }

  /// The message on the value (null for none); a change notifies the listeners.
  Text? get message => _message;
  set message(Text? v) {
    if (v == _message) return;
    _message = v;
    notifyListeners();
  }
}
