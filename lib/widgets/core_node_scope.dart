// The binding of the event tree (widgetLibrary.md WG11.2, WG11.4): a
// widget finds the nearest core node above it in the widget tree and
// emits there; the event then climbs the logical tree of core nodes
// (element → form controller → editor frame → app), not the widget tree.

import 'package:flutter/widgets.dart';

import '../core/events.dart';

/// Makes [node] the nearest core node of everything below it.
class CoreNodeScope extends InheritedWidget {
  /// Makes [node] the nearest core node of [child].
  const CoreNodeScope({super.key, required this.node, required super.child});

  /// The core node events from below are emitted on.
  final CoreNode node;

  /// The nearest core node above [context], or null. Registers no
  /// dependency, so it may be called in `initState`.
  static CoreNode? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<CoreNodeScope>()?.node;

  @override
  bool updateShouldNotify(CoreNodeScope oldWidget) => !identical(node, oldWidget.node);
}

/// `context.emit(…)` (WG11.4): emits [CyEvent]s on the nearest core node.
extension CoreNodeEmit on BuildContext {
  /// Emits [event] on the nearest core node; false when there is none.
  bool emit(CyEvent event) {
    final node = CoreNodeScope.maybeOf(this);
    if (node == null) return false;
    node.emit(event);
    return true;
  }
}
