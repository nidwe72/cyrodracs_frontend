// What every display widget shares (widgetLibrary.md WG8.1, WG9.1, phase
// WB6): a value model goes in, a renderer turns its value into text, a
// tone picks the colour role (design tokens through FieldColors, WG9.3).
// Display widgets never write their model: they are always read-only.

import 'package:flutter/material.dart';

import '../../core/display.dart';
import '../../core/text.dart' as core;
import '../../core/value_model.dart';
import '../../theme/field_colors.dart';
import '../fields/field_ids.dart';

/// A display widget: Alert, Badge, Chip, Card or status dot.
abstract class DisplayWidget extends StatefulWidget {
  /// Creates a display widget on [model].
  const DisplayWidget({
    super.key,
    required this.model,
    this.renderer = plainDisplay,
    this.tone = DisplayTone.neutral,
    this.label,
    this.testIdBase,
    this.loading = false,
  });

  /// The value shown (and the model's message, shown under the widget).
  final ValueModel<Object?> model;

  /// How the value becomes text (WG4.2); default [plainDisplay].
  final DisplayRenderer renderer;

  /// The colour role.
  final DisplayTone tone;

  /// The label: an Alert's and a Card's title, the field label above a
  /// Badge, Chips and a status dot; null = none.
  final core.Text? label;

  /// The base test ID (`field.<form>.<element>`, WG9.2); parts `.display`
  /// (the drawn widget) and `.value` (its text) are named from it.
  final String? testIdBase;

  /// The value is still loading: a thin progress bar instead of the value.
  final bool loading;

  /// Draws the widget for the current value.
  Widget buildDisplay(BuildContext context, DisplayWidgetState state);

  @override
  State<DisplayWidget> createState() => DisplayWidgetState();
}

/// The state of a [DisplayWidget]: redraws when the model says so.
class DisplayWidgetState extends State<DisplayWidget> {
  @override
  void initState() {
    super.initState();
    widget.model.addListener(_changed);
  }

  @override
  void didUpdateWidget(covariant DisplayWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.model, widget.model)) {
      oldWidget.model.removeListener(_changed);
      widget.model.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.model.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  /// The model's value.
  Object? get value => widget.model.value;

  /// The value as text (by the renderer).
  String get text => widget.renderer(value);

  /// The label's words, or null.
  String? get label => widget.label?.resolve();

  /// Part [part] of the widget, named from the base test ID.
  Widget part(String part, Widget child) => partTestId(widget.testIdBase, part, child);

  @override
  Widget build(BuildContext context) {
    final colors = FieldColors.of(context);
    final message = widget.model.message?.resolve();
    final body = widget.loading
        ? Padding(
            padding: EdgeInsets.symmetric(vertical: colors.spacing.small),
            child: const LinearProgressIndicator(minHeight: 2))
        : widget.buildDisplay(context, this);
    if (message == null) return body;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      body,
      Padding(
        padding: EdgeInsets.only(top: colors.spacing.extraSmall),
        child: Text(message, style: TextStyle(color: colors.error, fontSize: colors.type.small)),
      ),
    ]);
  }
}

/// [child] under a field label, aligned with the form's inputs (a floating
/// label, no outline); [child] alone without a label.
Widget labelledDisplay(BuildContext context, String? label, Widget child) {
  if (label == null) return child;
  return InputDecorator(
    decoration: InputDecoration(
      labelText: label,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      disabledBorder: InputBorder.none,
    ),
    child: Align(alignment: Alignment.centerLeft, child: child),
  );
}
