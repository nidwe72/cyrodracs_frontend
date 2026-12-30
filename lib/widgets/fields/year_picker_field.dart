import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/field_colors.dart';
import 'field_format.dart';
import 'field_ids.dart';
import 'field_model.dart';

/// YEAR_PICKER (FC3, `dataForms.md`): a year that can be typed, stepped
/// with ▲▼ (±1 year) or picked from a grid (📅) of the decade around the
/// value (around this year when empty), with ◀ ▶ to the previous or next
/// decade. It has no range of its own: wrong years are caught by a
/// ValidityRule (`validity.md`). Typed text that is a number counts (a
/// decimal is reported by the server); other text keeps the last value and
/// is marked "Not a number" on Save, like INPUT_NUMBER.
///
/// Writes typed values plainly, stepped ones with [ChangedBy.step] and
/// picked ones with [ChangedBy.pick] (the form checks them at different
/// times). Parts: `<base>.up`, `.down`, `.pick`, the grid `.years` with
/// `.prev`, `.next`, `.decade` and `.year.<year>`.
class YearPickerField extends FieldWidget<num?> {
  /// Creates a year picker on [model].
  const YearPickerField({super.key, required super.model, required super.label, this.testIdBase});

  /// The base test ID the parts are named from (given by the renderer).
  final String? testIdBase;

  @override
  State<YearPickerField> createState() => _YearPickerFieldState();
}

class _YearPickerFieldState extends FieldWidgetState<num?, YearPickerField> {
  late final TextEditingController _controller;
  final _grid = OverlayPortalController();
  final _link = LayerLink();
  final _tapGroup = Object();
  /// First year of the decade the open grid shows.
  int _decade = 0;

  @override
  void initState() {
    super.initState();
    final v = widget.model.value;
    _controller = TextEditingController(text: v == null ? '' : displayText(v));
  }

  /// A value from outside replaces the text (not when it is the year the
  /// text already holds), the cursor at its end.
  @override
  void showValue(num? value) {
    if (value != null && value == num.tryParse(_controller.text.trim())) return;
    final t = value == null ? '' : displayText(value);
    _controller.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// The year in the field: the typed number (a decimal rounded down), or
  /// null when the field is empty or holds no number.
  int? get _year => num.tryParse(_controller.text.trim())?.floor();

  void _show(int year) {
    _controller.value = TextEditingValue(
        text: '$year', selection: TextSelection.collapsed(offset: '$year'.length));
  }

  void _step(int delta) {
    if (readOnly) return;
    final year = (_year ?? DateTime.now().year) + delta;
    setState(() => _show(year));
    if (_grid.isShowing) setState(() => _decade = _decadeOf(year));
    write(year, how: ChangedBy.step);
  }

  static int _decadeOf(int year) => year - year % 10;

  void _toggleGrid() {
    if (readOnly) return;
    if (_grid.isShowing) {
      _grid.hide();
    } else {
      _decade = _decadeOf(_year ?? DateTime.now().year);
      _grid.show();
    }
    setState(() {});
  }

  void _pick(int year) {
    _grid.hide();
    setState(() => _show(year));
    write(year, how: ChangedBy.pick);
  }

  Widget _button(String part, IconData icon, String tooltip, VoidCallback onPressed) =>
      partTestId(widget.testIdBase, part, IconButton(
        icon: Icon(icon, size: part == 'pick' ? 18 : 22),
        tooltip: tooltip,
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 28, minHeight: 32),
        onPressed: readOnly ? null : onPressed,
      ));

  Widget _yearGrid(BuildContext context) {
    final colors = FieldColors.of(context);
    final selected = _year;
    final base = widget.testIdBase;
    Widget nav(String part, String text, int delta) => partTestId(base, part, TextButton(
          onPressed: () => setState(() => _decade += delta),
          style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact, foregroundColor: colors.onSurface),
          child: Text(text),
        ));
    Widget yearButton(int y) {
      final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(4));
      final child = Text('$y');
      return SizedBox(
        height: 32,
        child: y == selected
            ? FilledButton(
                onPressed: () => _pick(y),
                style: FilledButton.styleFrom(padding: EdgeInsets.zero, shape: shape),
                child: child)
            : TextButton(
                onPressed: () => _pick(y),
                style: TextButton.styleFrom(
                    padding: EdgeInsets.zero, foregroundColor: colors.onSurface, shape: shape),
                child: child),
      );
    }

    return CompositedTransformFollower(
      link: _link,
      targetAnchor: Alignment.bottomRight,
      followerAnchor: Alignment.topRight,
      offset: const Offset(0, 4),
      child: Align(
        alignment: Alignment.topRight,
        child: TapRegion(
          groupId: _tapGroup,
          // Clicks in the grid keep the text field's focus (the element is
          // not left)
          child: TextFieldTapRegion(
            child: partTestId(base, 'years', Material(
                elevation: 4,
                borderRadius: BorderRadius.circular(6),
                color: colors.surface,
                child: SizedBox(
                  width: 350,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Row(children: [
                        nav('prev', '◀ ${_decade - 10}s', -10),
                        Expanded(
                          child: partTestId(base, 'decade', Text('$_decade – ${_decade + 9}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontWeight: FontWeight.bold))),
                        ),
                        nav('next', '${_decade + 10}s ▶', 10),
                      ]),
                      const SizedBox(height: 4),
                      // Rows of four years (no GridView: a scrollable on the
                      // web page would take the clicks of its cells)
                      for (var row = _decade; row < _decade + 10; row += 4)
                        Row(children: [
                          for (var y = row; y < row + 4; y++)
                            Expanded(
                              // Keyed by year: the web page keeps a semantics
                              // node's test ID when only the ID changes
                              key: ValueKey('year.$y'),
                              child: y >= _decade + 10
                                  ? const SizedBox()
                                  : Padding(
                                      padding: const EdgeInsets.all(2),
                                      child: partTestId(base, 'year.$y', yearButton(y)),
                                    ),
                            ),
                        ]),
                    ]),
                  ),
                ),
              )),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final field = TextFormField(
      controller: _controller,
      enabled: enabled,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: label,
        errorText: message,
        suffixIcon: Padding(
          padding: const EdgeInsets.only(right: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _button('up', Icons.arrow_drop_up, 'Next year', () => _step(1)),
              _button('down', Icons.arrow_drop_down, 'Previous year', () => _step(-1)),
              _button('pick', Icons.calendar_today, 'Choose a year', _toggleGrid),
            ],
          ),
        ),
      ),
      validator: (v) => v != null && v.trim().isNotEmpty && num.tryParse(v.trim()) == null
          ? 'Not a number'
          : null,
      onChanged: (v) {
        final t = v.trim();
        // Invalid text keeps the last valid value; the validator reports it.
        if (t.isEmpty) {
          write(null);
        } else if (num.tryParse(t) != null) {
          write(num.parse(t));
        }
        if (_grid.isShowing && _year != null) setState(() => _decade = _decadeOf(_year!));
      },
    );
    void close() {
      if (_grid.isShowing) setState(_grid.hide);
    }
    return OverlayPortal(
      controller: _grid,
      overlayChildBuilder: _yearGrid,
      child: CompositedTransformTarget(
        link: _link,
        // A click outside the field and its grid, or Escape, closes the grid
        child: TapRegion(
          groupId: _tapGroup,
          onTapOutside: (_) => close(),
          child: CallbackShortcuts(
            bindings: {const SingleActivator(LogicalKeyboardKey.escape): close},
            child: field,
          ),
        ),
      ),
    );
  }
}
