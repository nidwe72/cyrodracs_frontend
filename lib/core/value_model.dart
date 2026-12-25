// The value model (widgetLibrary.md WG4.1): one value, a read-only flag and
// a message.

import 'notifier.dart';
import 'text.dart';

class ValueModel<T> with CoreNotifier {
  ValueModel(T value, {bool readOnly = false, Text? message})
      : _value = value,
        _readOnly = readOnly,
        _message = message;

  T _value;
  bool _readOnly;
  Text? _message;

  T get value => _value;
  set value(T v) {
    if (v == _value) return;
    _value = v;
    notifyListeners();
  }

  bool get readOnly => _readOnly;
  set readOnly(bool v) {
    if (v == _readOnly) return;
    _readOnly = v;
    notifyListeners();
  }

  Text? get message => _message;
  set message(Text? v) {
    if (v == _message) return;
    _message = v;
    notifyListeners();
  }
}
