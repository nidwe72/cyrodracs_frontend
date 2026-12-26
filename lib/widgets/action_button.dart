import 'package:flutter/material.dart';

import '../core/action.dart';
import '../core/text.dart' as core;
import '../theme/app_theme.dart';
import '../theme/field_colors.dart';
import 'fields/field_ids.dart';

/// How an [ActionButton] looks.
enum ActionButtonKind {
  /// A raised button with the label (a form's Save).
  elevated,

  /// A flat button with the label (a dialog's Cancel).
  text,

  /// An icon button with the label as its tooltip (a table's "+").
  icon,

  /// A small icon in a table cell with the label as its tooltip
  /// ([AppTheme.actionIcon]).
  cellIcon,
}

/// The icon of an action's icon name ([ActionModel.icon]).
const actionIcons = <String, IconData>{
  'add': Icons.add,
  'remove': Icons.close,
  'delete': Icons.delete,
  'edit': Icons.edit,
  'save': Icons.save,
  'back': Icons.arrow_back,
};

/// A button drawn from an action model (widgetLibrary.md WG11.1): its
/// label, icon, enabled and the reason when not (as the tooltip), its
/// confirmation (a dialog asked before it runs) and running. A click runs
/// the action; while it runs a further click does nothing. The test ID is
/// the caller's, as for any widget (WG9.2); a confirmation's buttons are
/// `dialog.cancel` and `dialog.confirm`.
class ActionButton extends StatefulWidget {
  /// Creates the button of [action].
  const ActionButton({
    super.key,
    required this.action,
    this.kind = ActionButtonKind.elevated,
    this.destructive = false,
    this.showRunning = false,
    this.iconSize = AppTheme.iconSize,
  });

  /// The action the button shows and runs.
  final ActionModel action;
  /// How the button is drawn (elevated, outlined, text, icon).
  final ActionButtonKind kind;

  /// Drawn in the destructive colour (Delete, Discard).
  final bool destructive;

  /// While the action runs the button is disabled and shows a spinner.
  /// Off by default: the form's buttons keep their look while they work.
  final bool showRunning;

  /// The size of the button's icon.
  final double iconSize;

  @override
  State<ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<ActionButton> {
  @override
  void initState() {
    super.initState();
    widget.action.addListener(_changed);
  }

  @override
  void didUpdateWidget(ActionButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.action, widget.action)) {
      oldWidget.action.removeListener(_changed);
      widget.action.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.action.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _press() async {
    final action = widget.action;
    final confirmation = action.confirmation;
    if (confirmation != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(action.label.resolve()),
          content: Text(confirmation.resolve()),
          actions: [
            partTestId('dialog', 'cancel',
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel'))),
            partTestId('dialog', 'confirm',
                TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('OK'))),
          ],
        ),
      );
      if (ok != true) return;
    }
    await action.run();
  }

  @override
  Widget build(BuildContext context) {
    final action = widget.action;
    final running = widget.showRunning && action.running;
    final VoidCallback? onPressed = action.enabled && action.onRun != null && !running ? _press : null;
    final label = action.label.resolve();
    final reason = action.disabledReason?.resolve();
    final iconData = actionIcons[action.icon];
    final destructive = widget.destructive ? FieldColors.of(context).destructive : null;
    Widget spinner() => SizedBox(
        width: widget.iconSize,
        height: widget.iconSize,
        child: const CircularProgressIndicator(strokeWidth: 2));
    final Widget button = switch (widget.kind) {
      ActionButtonKind.elevated => ElevatedButton(
          onPressed: onPressed,
          style: destructive == null ? null : ElevatedButton.styleFrom(foregroundColor: destructive),
          child: running ? spinner() : Text(label)),
      ActionButtonKind.text => TextButton(
          onPressed: onPressed,
          style: destructive == null ? null : TextButton.styleFrom(foregroundColor: destructive),
          child: running ? spinner() : Text(label)),
      ActionButtonKind.icon => IconButton(
          icon: running ? spinner() : Icon(iconData, size: widget.iconSize, color: destructive),
          tooltip: reason ?? label,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          onPressed: onPressed,
        ),
      ActionButtonKind.cellIcon =>
        AppTheme.actionIcon(icon: iconData ?? Icons.circle, tooltip: reason ?? label, onTap: onPressed),
    };
    // The reason why a labelled button is disabled, as its tooltip
    if (reason != null && (widget.kind == ActionButtonKind.elevated || widget.kind == ActionButtonKind.text)) {
      return Tooltip(message: reason, child: button);
    }
    return button;
  }
}

/// An action that runs [run] when clicked, with a literal [label] (today's
/// words, widgetLibrary.md WG4.7).
ActionModel literalAction(String label, Future<void> Function() run, {String? icon}) =>
    ActionModel(label: core.Text.literal(label), icon: icon, onRun: run);
