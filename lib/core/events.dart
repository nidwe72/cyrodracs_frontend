// The event tree (widgetLibrary.md WG11.2, WG11.3): an event starts at the
// node that emits it and climbs a logical tree of core nodes,
// synchronously, innermost first (element → form controller → editor
// frame → app). No Dart Stream.
//
// - on<T>() returns a subscription; the binding cancels it in dispose.
// - Events raised during a delivery wait until it ends (one queue for the
//   whole isolate: the UI is single-threaded).
// - A listener that throws is logged ([CoreNode.onListenerError]) and
//   skipped; the others still run.
// - Handling an event ([CyEvent.stop]) stops it for outer nodes only.
// - A parent sends a command to one known target ([CoreNode.command]).

import 'dart:collection';
import 'dart:developer' as developer;

/// The base of every event (WG11.4: apps extend it for custom events).
abstract class CyEvent {
  /// Creates an event; its source is set when it is emitted.
  CyEvent();

  /// The node that emitted the event; set by [CoreNode.emit].
  CoreNode? source;

  bool _stopped = false;

  /// Whether a listener has handled the event (outer nodes skip it).
  bool get stopped => _stopped;

  /// Handled: the event climbs no further. Listeners on the current node
  /// still run.
  void stop() => _stopped = true;
}

/// A field's value changed; emitted after the model has settled (WG11.3).
class ValueChanged extends CyEvent {
  /// The key of the field whose value changed.
  final String key;
  /// The value before the change.
  final Object? oldValue;
  /// The value after the change.
  final Object? newValue;
  /// Creates the event for field [key] with its old and new value.
  ValueChanged(this.key, {this.oldValue, this.newValue});

  @override
  String toString() => 'ValueChanged($key: $oldValue → $newValue)';
}

/// A registration from [CoreNode.on] or [CoreNode.onCommand].
class Subscription {
  Subscription._(this._cancel);
  void Function()? _cancel;

  /// Whether the registration is still active (not cancelled).
  bool get isActive => _cancel != null;

  /// Cancels the registration; calling it again does nothing.
  void cancel() {
    _cancel?.call();
    _cancel = null;
  }
}

class _Listener {
  final bool Function(CyEvent) accepts;
  final void Function(CyEvent) call;
  _Listener(this.accepts, this.call);
}

/// A node of the logical tree (WG11.2). Controllers set the parent links.
class CoreNode {
  /// Creates a node with an optional [parent] and [name].
  CoreNode({this.parent, this.name});

  /// The next node outwards; null at the app.
  CoreNode? parent;

  /// A name for logs and tests.
  final String? name;

  final List<_Listener> _listeners = [];
  final Map<String, void Function(Map<String, Object?>)> _commands = {};

  /// Where a throwing listener is reported; tests may replace it.
  static void Function(Object error, StackTrace stack) onListenerError =
      (error, stack) => developer.log('event listener failed',
          name: 'cyrodracs.events', error: error, stackTrace: stack);

  static bool _delivering = false;
  static final Queue<(CoreNode, CyEvent)> _pending = Queue();

  /// Listens to events of type [T] emitted here or by a node below.
  Subscription on<T extends CyEvent>(void Function(T event) listener) {
    final entry = _Listener((e) => e is T, (e) => listener(e as T));
    _listeners.add(entry);
    return Subscription._(() => _listeners.remove(entry));
  }

  /// How many event listeners are registered on this node.
  int get listenerCount => _listeners.length;

  /// The same as [listenerCount], under a name no subclass shadows (the
  /// form controller's [listenerCount] counts its model listeners).
  int get eventListenerCount => _listeners.length;

  /// How many command handlers are registered on this node.
  int get commandCount => _commands.length;

  /// Emits [event] here; it climbs to the root, innermost first. Raised
  /// during another delivery, it is delivered after that one ends.
  void emit(CyEvent event) {
    event.source ??= this;
    _pending.add((this, event));
    if (_delivering) return;
    _delivering = true;
    try {
      while (_pending.isNotEmpty) {
        final (node, e) = _pending.removeFirst();
        _deliver(node, e);
      }
    } finally {
      _delivering = false;
    }
  }

  static void _deliver(CoreNode start, CyEvent event) {
    for (CoreNode? node = start; node != null; node = node.parent) {
      for (final l in List.of(node._listeners)) {
        if (!node._listeners.contains(l) || !l.accepts(event)) continue;
        try {
          l.call(event);
        } catch (error, stack) {
          onListenerError(error, stack);
        }
      }
      if (event.stopped) return;
    }
  }

  /// Registers what this node does on command [name] ("reload",
  /// "refresh"); one handler per name, a new one replaces the old.
  Subscription onCommand(String name, void Function(Map<String, Object?> args) handler) {
    _commands[name] = handler;
    return Subscription._(() {
      if (identical(_commands[name], handler)) _commands.remove(name);
    });
  }

  /// Sends command [name] to this node (the one known target). Returns
  /// false when the node has no handler for it.
  bool command(String name, [Map<String, Object?> args = const {}]) {
    final handler = _commands[name];
    if (handler == null) return false;
    handler(args);
    return true;
  }
}
