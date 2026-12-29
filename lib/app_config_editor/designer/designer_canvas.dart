// The designer's schematic canvas (formDesigner.md DS3.3, DS3.4, DS4.1,
// DS4.2, DS4.16; parley FD2 B, FD7 D; phase D1b): the form's content slot
// as a frame with its layout tag, one box per piece (kind, code, editor,
// label, binding, badges; a red box for a broken piece; a plain box for a
// kind the canvas does not know), a Table's columns as header boxes. The
// places between the pieces light up while a tool is active or a piece is
// dragged; a blue bar shows where it lands. Inputs are inert.

import 'package:flutter/material.dart';

import '../../widgets/test_id.dart';
import '../app_config_service.dart';
import 'designer_model.dart';

/// What the admin adds or moves on the canvas.
sealed class DesignerTool {
  const DesignerTool();

  /// The tool's name in the canvas hint ("email", "addresses").
  String get name;
}

/// A field of the form's entity becomes an Input (DS4.1).
class AddField extends DesignerTool {
  const AddField(this.path, this.field);

  /// The binding path (`email`, `nationality.name`).
  final String path;
  final BindingCompletion field;

  @override
  String get name => path;
}

/// A reverse link becomes a Table with its link, row form and columns (DS4.1).
class AddReverseLink extends DesignerTool {
  const AddReverseLink(this.link);

  final ReverseLink link;

  @override
  String get name => link.suggestedCode;
}

/// A kind of the Pieces tab becomes an empty piece (D1: Table).
class AddKind extends DesignerTool {
  const AddKind(this.kind);

  final String kind;

  @override
  String get name => kind;
}

/// A piece of the form dragged to another place (DS4.2).
class MovePiece extends DesignerTool {
  const MovePiece(this.id, this.code);

  final int id;
  final String code;

  @override
  String get name => code;
}

/// The canvas of [form].
class DesignerCanvas extends StatelessWidget {
  const DesignerCanvas({
    super.key,
    required this.form,
    this.selectedId,
    this.tool,
    this.hidden = const {},
    required this.onSelect,
    required this.onPlace,
    required this.onPlus,
    required this.onMoveColumn,
    this.width,
  });

  final DesignerForm form;

  /// The selected node (a piece or a column), shared with the tree.
  final int? selectedId;

  /// The active tool (pick and click); null: none.
  final DesignerTool? tool;

  /// The codes of the pieces hidden for the chosen record (dimmed, FD4 C).
  final Set<String> hidden;

  final void Function(int id) onSelect;

  /// [tool] (the active one or a dropped one) goes to place [position]
  /// among the content's pieces (0: before the first).
  final void Function(DesignerTool tool, int position) onPlace;

  /// The '+' handle at place [position].
  final void Function(int position) onPlus;

  /// Column [columnId] of Table [tableId] moves to [position] among its columns.
  final void Function(int tableId, int columnId, int position) onMoveColumn;

  /// The width of the chosen width class (desktop: null, as wide as there is).
  final double? width;

  @override
  Widget build(BuildContext context) {
    final boxes = form.boxes;
    final frame = Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.blueGrey.shade200, style: BorderStyle.solid),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Align(
          alignment: Alignment.centerLeft,
          child: testId(
            'designer.slot.content',
            Text('content (${form.layout ?? 'FormLayout'})',
                style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade600, fontStyle: FontStyle.italic)),
          ),
        ),
        for (var i = 0; i < boxes.length; i++) ...[
          _Gap(position: i, tool: tool, onPlace: onPlace, onPlus: onPlus),
          _box(context, boxes[i]),
        ],
        if (boxes.isEmpty)
          _Gap(position: 0, tool: tool, onPlace: onPlace, onPlus: onPlus, empty: true)
        else
          _Gap(position: boxes.length, tool: tool, onPlace: onPlace, onPlus: onPlus),
      ]),
    );
    final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      testId(
        'designer.form',
        Text('Form ${form.code}${form.label == null ? '' : ' · ${form.label}'}',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
      ),
      if (form.entity != null)
        Text('entity ${form.entity}', style: TextStyle(fontSize: 11, color: Colors.grey.shade700)),
      const SizedBox(height: 8),
      frame,
      if (tool != null && tool is! MovePiece)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: testId(
            'designer.toolHint',
            Text('Click a blue place to add ${tool!.name}; Esc ends the tool.',
                style: TextStyle(fontSize: 12, color: Colors.blue.shade800)),
          ),
        ),
    ]);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: width ?? 960), child: body),
      ),
    );
  }

  Widget _box(BuildContext context, DesignerBox b) {
    final selected = b.id != null && b.id == selectedId;
    final isHidden = hidden.contains(b.code);
    final border = b.broken
        ? Colors.red.shade400
        : selected
            ? Colors.blue.shade600
            : Colors.grey.shade400;
    final card = Container(
      margin: const EdgeInsets.symmetric(vertical: 1),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: b.broken
            ? Colors.red.shade50
            : selected
                ? Colors.blue.shade50
                : b.known
                    ? Colors.white
                    : Colors.grey.shade100,
        border: Border.all(color: border, width: selected ? 2 : 1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          if (isHidden)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Tooltip(
                message: 'hidden for this record${b.visibilityRule == null ? '' : ' (rule ${b.visibilityRule})'}',
                child: const Icon(Icons.visibility_off, size: 14),
              ),
            ),
          Expanded(
            child: Text(b.title + (b.mandatory ? ' *' : ''),
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500), overflow: TextOverflow.ellipsis),
          ),
          for (final badge in b.badges)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: testId(
                'designer.box.${b.code}.badge',
                Tooltip(
                  message: badge.startsWith('⚠') ? b.warnings.join('\n') : badge,
                  child: Text(badge, style: TextStyle(fontSize: 11, color: Colors.grey.shade800)),
                ),
              ),
            ),
        ]),
        if (b.subtitle.isNotEmpty)
          Text(b.subtitle, style: TextStyle(fontSize: 11, color: Colors.grey.shade700), overflow: TextOverflow.ellipsis),
        for (final p in b.problems)
          testId('designer.box.${b.code}.problem', Text(p, style: TextStyle(fontSize: 11, color: Colors.red.shade700))),
        if (b.isTable) _columns(b),
        if (b.children.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 8, top: 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final c in b.children) _box(context, c),
            ]),
          ),
      ]),
    );
    Widget shown = Opacity(opacity: isHidden ? 0.45 : 1, child: card);
    shown = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: b.id == null ? null : () => onSelect(b.id!),
      child: shown,
    );
    // only the content's own pieces move on the canvas in D1 (FD26 A)
    if (b.id != null && form.boxes.contains(b)) {
      shown = Draggable<DesignerTool>(
        data: MovePiece(b.id!, b.code),
        feedback: Material(
          elevation: 4,
          child: Container(
            padding: const EdgeInsets.all(8),
            color: Colors.blue.shade50,
            child: Text(b.title, style: const TextStyle(fontSize: 13)),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.3, child: card),
        child: shown,
      );
    }
    return testId('designer.box.${b.code}', shown);
  }

  /// A Table's columns as header boxes, reordered by dragging (DS4.16).
  Widget _columns(DesignerBox table) {
    final cols = table.columns;
    Widget target(int position) => DragTarget<int>(
          onWillAcceptWithDetails: (d) => cols.any((c) => c.id == d.data),
          onAcceptWithDetails: (d) {
            final from = cols.indexWhere((c) => c.id == d.data);
            final to = position > from ? position - 1 : position;
            if (from >= 0 && to != from && table.id != null) onMoveColumn(table.id!, d.data, to);
          },
          builder: (context, candidates, _) => Container(
            width: candidates.isEmpty ? 4 : 6,
            height: 24,
            color: candidates.isEmpty ? Colors.transparent : Colors.blue.shade600,
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (var i = 0; i < cols.length; i++) ...[
          target(i),
          _column(cols[i]),
        ],
        target(cols.length),
        if (cols.isEmpty) Text('no columns', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
      ]),
    );
  }

  Widget _column(DesignerColumn c) {
    final selected = c.id != null && c.id == selectedId;
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: selected ? Colors.blue.shade100 : Colors.blueGrey.shade50,
        border: Border.all(color: selected ? Colors.blue.shade600 : Colors.blueGrey.shade200),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(c.title, style: const TextStyle(fontSize: 11)),
    );
    if (c.id == null) return chip;
    return testId(
      'designer.column.${c.code}',
      Draggable<int>(
        data: c.id,
        feedback: Material(elevation: 4, child: chip),
        child: GestureDetector(onTap: () => onSelect(c.id!), child: chip),
      ),
    );
  }
}

/// A place between two pieces (or in the empty slot): lights up while a
/// tool is active or something is dragged over it, takes a click of the
/// active tool or a drop; its '+' handle opens the short list.
class _Gap extends StatefulWidget {
  const _Gap({required this.position, required this.tool, required this.onPlace, required this.onPlus, this.empty = false});

  final int position;
  final DesignerTool? tool;
  final void Function(DesignerTool tool, int position) onPlace;
  final void Function(int position) onPlus;
  final bool empty;

  @override
  State<_Gap> createState() => _GapState();
}

class _GapState extends State<_Gap> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final tool = widget.tool;
    return DragTarget<DesignerTool>(
      onAcceptWithDetails: (d) => widget.onPlace(d.data, widget.position),
      builder: (context, candidates, _) {
        final dragging = candidates.isNotEmpty;
        final lit = tool != null || dragging;
        final bar = Container(
          height: widget.empty ? 36 : (lit ? 14 : 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: dragging || (_hover && tool != null)
                ? Colors.blue.shade600
                : lit
                    ? Colors.blue.shade100
                    : Colors.transparent,
            borderRadius: BorderRadius.circular(2),
          ),
          child: widget.empty && !lit
              ? Text('+ add to content', style: TextStyle(fontSize: 12, color: Colors.grey.shade600))
              : (!lit
                  ? Opacity(
                      opacity: _hover ? 1 : 0.25,
                      child: testId('designer.gap.${widget.position}.plus',
                          InkWell(onTap: () => widget.onPlus(widget.position), child: const Icon(Icons.add_circle_outline, size: 12))),
                    )
                  : null),
        );
        return MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: testId(
            'designer.gap.${widget.position}',
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: tool != null
                  ? () => widget.onPlace(tool, widget.position)
                  : widget.empty
                      ? () => widget.onPlus(widget.position)
                      : null,
              child: bar,
            ),
          ),
        );
      },
    );
  }
}
