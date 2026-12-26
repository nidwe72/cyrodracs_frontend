// The action model (widgetLibrary.md WG11.1): what a button or menu entry
// draws: a Text label, an icon, enabled and the reason when not, a
// confirmation, running. Actions are what a user can trigger; events are
// what happened (WG11.2).

import 'notifier.dart';
import 'text.dart';

/// A user action: what a button or menu entry draws and runs (WG11.1).
class ActionModel with CoreNotifier {
  /// Creates an action with its [label], optional [icon], enabled state (or a disabled reason), confirmation and what it runs.
  ActionModel({
    required this.label,
    this.icon,
    bool enabled = true,
    Text? disabledReason,
    this.confirmation,
    this.onRun,
  })  : _enabled = enabled,
        _disabledReason = disabledReason;

  /// The text the button or menu entry shows.
  final Text label;

  /// The icon's name; the binding maps it to an icon.
  final String? icon;

  /// Asked before [run] when set (the binding shows the dialog).
  final Text? confirmation;

  /// What the action does.
  final Future<void> Function()? onRun;

  bool _enabled;
  Text? _disabledReason;
  bool _running = false;

  /// Whether the action is enabled.
  bool get enabled => _enabled;

  /// Why the action is disabled (a tooltip); null when enabled.
  Text? get disabledReason => _enabled ? null : _disabledReason;

  /// Whether the action is running now.
  bool get running => _running;

  /// Enables the action, or disables it with [reason].
  void setEnabled(bool enabled, {Text? reason}) {
    if (enabled == _enabled && reason == _disabledReason) return;
    _enabled = enabled;
    _disabledReason = enabled ? null : reason;
    notifyListeners();
  }

  /// Whether a click does anything now.
  bool get canRun => _enabled && !_running && onRun != null;

  /// Runs the action (after the confirmation, which the binding asks).
  /// Does nothing when it cannot run; [running] is true meanwhile.
  Future<void> run() async {
    if (!canRun) return;
    _running = true;
    notifyListeners();
    try {
      await onRun!();
    } finally {
      _running = false;
      notifyListeners();
    }
  }
}
