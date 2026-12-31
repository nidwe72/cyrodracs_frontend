// The handles of a box on the canvas (formDesigner.md DS4.6; D3-5; phase
// D3b): the share badge of a piece in an HBox ("width 1" without a value; a
// click steps 1 → 2 → 3 → 1), the height share of a table (or a Tabs) in a
// form that fills the window ("height 2"; not on inline forms, not in a
// wizard form), and the span handle of a piece in a Grid ("span 2"),
// dragged sideways it snaps to whole columns, capped at the columns; a click
// steps it too. Each change is saved on release as one step.

import 'package:flutter/material.dart';

import '../../widgets/test_id.dart';
import 'designer_model.dart';

/// Which handles box [b] gets in [form] (null: none).
({bool width, bool height, int? spanOf}) handlesOf(DesignerForm form, DesignerBox b) {
  final slot = b.slot;
  if (slot == null || b.id == null || b.isPage) return (width: false, height: false, spanOf: null);
  final width = slot.layout == 'HBoxLayout' && !b.isFormRef;
  // a table (or a Tabs) standing in the form's content or a tab's content of
  // a Tabs there shares the height of a form that fills the window
  final inContent = slot.formContent || (slot.owner?.isPage == true && slot.owner?.slot?.owner?.slot?.formContent == true);
  final height = form.fillsWindow && !form.isWizard && inContent && (b.isTable || b.kind == 'Tabs');
  final spanOf = slot.layout == 'GridLayout' ? slot.columns : null;
  return (width: width, height: height, spanOf: spanOf);
}

/// The next share of a click: 1 → 2 → 3 → 1.
int nextShare(int share) => share >= 3 ? 1 : share + 1;

/// A small badge with [text]; [onTap] steps it.
class HandleBadge extends StatelessWidget {
  const HandleBadge({super.key, required this.id, required this.text, required this.tooltip, this.onTap});

  final String id;
  final String text;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => testId(
        id,
        Tooltip(
          message: tooltip,
          child: InkWell(
            onTap: onTap,
            child: Container(
              margin: const EdgeInsets.only(left: 6),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: Colors.indigo.shade50,
                border: Border.all(color: Colors.indigo.shade200),
                borderRadius: BorderRadius.circular(3),
              ),
              child: Text(text, style: TextStyle(fontSize: 10, color: Colors.indigo.shade800)),
            ),
          ),
        ),
      );
}

/// The span handle of a piece in a Grid of [columns] columns: "span n";
/// dragged sideways by the width of a column it snaps to whole columns,
/// capped; a click steps it; [onSpan] on release.
class SpanHandle extends StatefulWidget {
  const SpanHandle({super.key, required this.id, required this.span, required this.columns, required this.columnWidth, required this.onSpan});

  final String id;
  final int span;
  final int columns;

  /// The width of one column on the canvas (the cell's width / its span).
  final double Function() columnWidth;
  final void Function(int span) onSpan;

  @override
  State<SpanHandle> createState() => _SpanHandleState();
}

class _SpanHandleState extends State<SpanHandle> {
  double _dx = 0;
  bool _dragging = false;

  int get _shown {
    if (!_dragging) return widget.span;
    final w = widget.columnWidth();
    final steps = w <= 0 ? 0 : (_dx / w).round();
    return (widget.span + steps).clamp(1, widget.columns);
  }

  @override
  Widget build(BuildContext context) => testId(
        widget.id,
        Tooltip(
          message: 'column span: drag sideways or click (1 to ${widget.columns})',
          child: MouseRegion(
            cursor: SystemMouseCursors.resizeLeftRight,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => widget.onSpan(widget.span >= widget.columns ? 1 : widget.span + 1),
              onHorizontalDragStart: (_) => setState(() {
                _dx = 0;
                _dragging = true;
              }),
              onHorizontalDragUpdate: (d) => setState(() => _dx += d.delta.dx),
              onHorizontalDragEnd: (_) {
                final span = _shown;
                setState(() => _dragging = false);
                if (span != widget.span) widget.onSpan(span);
              },
              child: Container(
                margin: const EdgeInsets.only(left: 6),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: _dragging ? Colors.indigo.shade100 : Colors.indigo.shade50,
                  border: Border.all(color: Colors.indigo.shade300),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Text('span $_shown ⇔', style: TextStyle(fontSize: 10, color: Colors.indigo.shade800)),
              ),
            ),
          ),
        ),
      );
}
