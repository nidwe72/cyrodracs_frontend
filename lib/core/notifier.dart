// The core's small synchronous listeners (widgetLibrary.md WG3.4): the
// binding wraps them in Flutter `Listenable`s. No Flutter here.

/// A listener without arguments.
typedef CoreListener = void Function();

/// Calls its listeners synchronously, in the order they were added. A
/// listener removed during a notification is not called any more; one
/// added during it is called from the next notification on.
mixin CoreNotifier {
  final List<CoreListener> _listeners = [];

  /// Registers [listener].
  void addListener(CoreListener listener) => _listeners.add(listener);

  /// Unregisters [listener].
  void removeListener(CoreListener listener) => _listeners.remove(listener);

  /// How many listeners are registered (WG7: "listener count after 10
  /// returns from a row").
  int get listenerCount => _listeners.length;

  /// Calls every registered listener.
  void notifyListeners() {
    for (final l in List.of(_listeners)) {
      if (_listeners.contains(l)) l();
    }
  }
}
