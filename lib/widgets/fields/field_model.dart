// What every field widget shares (widgetLibrary.md WG9.1): a value model
// goes in, the user's changes go out into it; read-only and a message come
// from the model too.
//
// A field reads the model's value when it is built for the first time and
// keeps what the user edits itself from then on (as the form's fields
// always did): a later change of the value from outside does not reach an
// open field. The form renderer passes a [BoundValueModel], a view of one
// field of the controller's record model.

import 'package:flutter/widgets.dart';

import '../../core/text.dart' as core;
import '../../core/value_model.dart';

/// How a field's own buttons changed its value (the year picker's grid
/// and ▲▼); null = by the user typing or picking in the usual way.
enum ChangedBy {
  /// Picked from a list or grid: checked at once.
  pick,

  /// Stepped with ▲▼: checked 300 ms after the last click.
  step,
}

/// A value model that is a view of a value kept elsewhere (one field of
/// the form's record model): [value] reads it through [read]; a change
/// the user makes goes to [write] with how it was made, every time, also
/// when it equals the current value.
class BoundValueModel<T> extends ValueModel<T> {
  /// Creates a view that reads through [read] and writes through [write].
  BoundValueModel({required T Function() read, required this.write, super.readOnly})
      : _read = read,
        super(read());

  final T Function() _read;
  /// Takes a change the user makes, with how it was made.
  final void Function(T value, ChangedBy? how) write;

  @override
  T get value => _read();

  @override
  set value(T v) => write(v, null);
}

/// Writes the user's change [value] into [model]; [how] when the field's
/// own buttons made it.
void writeField<T>(ValueModel<T> model, T value, {ChangedBy? how}) {
  final m = model;
  if (m is BoundValueModel<T>) {
    m.write(value, how);
  } else {
    m.value = value;
  }
}

/// A field widget: a value model and a label.
abstract class FieldWidget<T> extends StatefulWidget {
  /// Creates a field on [model] with [label].
  const FieldWidget({super.key, required this.model, required this.label});

  /// The value, read-only flag and message (widgetLibrary.md WG4.1).
  final ValueModel<T> model;

  /// The field's label as the form shows it (with " *" when mandatory).
  final core.Text label;
}

/// The state of a [FieldWidget]: redraws when the model says so.
abstract class FieldWidgetState<T, W extends FieldWidget<T>> extends State<W> {
  @override
  void initState() {
    super.initState();
    widget.model.addListener(_modelChanged);
  }

  @override
  void didUpdateWidget(covariant W oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.model, widget.model)) {
      oldWidget.model.removeListener(_modelChanged);
      widget.model.addListener(_modelChanged);
    }
  }

  @override
  void dispose() {
    widget.model.removeListener(_modelChanged);
    super.dispose();
  }

  void _modelChanged() {
    if (mounted) setState(() {});
  }

  /// The label's words.
  String get label => widget.label.resolve();

  /// Read-only: the field shows its value but takes no changes.
  bool get readOnly => widget.model.readOnly;

  /// The model's message, or null.
  String? get message => widget.model.message?.resolve();

  /// `enabled` for a Material input: false when read-only, else the
  /// input's default.
  bool? get enabled => readOnly ? false : null;

  /// Writes the user's change (nothing when read-only).
  void write(T value, {ChangedBy? how}) {
    if (readOnly) return;
    writeField(widget.model, value, how: how);
  }
}
