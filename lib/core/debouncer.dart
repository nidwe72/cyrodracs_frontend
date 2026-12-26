import 'dart:async';

/// Debounces a callback so that rapid invocations only fire once after a
/// quiet period. Used by per-column text/numeric filter inputs to delay
/// refetching until the user stops typing.
class Debouncer {
  /// Creates a debouncer that waits [duration] (300 ms by default).
  Debouncer({this.duration = const Duration(milliseconds: 300)});

  /// The quiet period before the callback fires.
  final Duration duration;
  Timer? _timer;

  /// Schedules [action] after the quiet period, cancelling a pending one.
  void run(void Function() action) {
    _timer?.cancel();
    _timer = Timer(duration, action);
  }

  /// Cancels the pending callback, if any.
  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  /// Cancels the pending callback; call when the owner goes away.
  void dispose() => cancel();
}
