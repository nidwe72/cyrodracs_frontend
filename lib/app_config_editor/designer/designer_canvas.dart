// The designer's schematic canvas (formDesigner.md DS3.3, DS3.4, DS3.8,
// DS3.9, DS4.1, DS4.2, DS4.16; parley FD2 B, FD7 D, FD47 D; phases D1b,
// D2b): the form's slots (title, content) as frames with their tags, one box
// per piece (kind, code, editor, label, binding, badges; a red box for a
// broken piece) with every slot of it as a frame of its own, the children of
// a Box, a Tabs and a Wizard as places of the piece, the pages of Tabs and
// Wizards stacked, a Table's columns as header boxes, the ghost buttons of
// the form and its Tables faint. Every place is drawn quiet (a thin line
// with a small ＋); while a tool is active or something is dragged the
// places where it fits grow blue (with the rule badge of a container on
// the way), the others stay thin and show red under the pointer; a drop or
// click there is refused in the admin's words. The canvas scrolls while
// dragging near its top and bottom edges.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/grid_placement.dart';
import '../../core/rendered.dart' show kCompactWidth;
import '../../widgets/test_id.dart';
import '../app_config_service.dart';
import '../config_kinds.dart';
import 'designer_model.dart';
import 'handles.dart';

/// The widths of the width switch (FD19 A): only the canvas and the
/// Preview get narrower; the width-class defaults do the rest. Desktop is at
/// least 1024 px (FD83 A, DS3.11): on a narrower pane the canvas and the
/// Preview scroll sideways.
enum DesignerWidth {
  desktop(1024),
  tablet(768),
  phone(390);

  const DesignerWidth(this.px);

  final double px;

  /// The width drawn on a pane of [available] px: desktop takes the pane
  /// when it is wider, tablet and phone are exact.
  double on(double available) => this == desktop && available > px ? available : px;
}

/// Lays [child] out at [width] of the chosen width class (DS3.11): centred
/// when the pane is wider, else in a sideways scroll view.
Widget atDesignerWidth(DesignerWidth width, Widget Function(double px) child) => LayoutBuilder(builder: (context, c) {
      final available = c.hasBoundedWidth ? c.maxWidth : width.px;
      final px = width.on(available);
      if (px <= available) {
        return Align(alignment: Alignment.topCenter, child: SizedBox(width: px, child: child(px)));
      }
      return Scrollbar(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(width: px, height: c.hasBoundedHeight ? c.maxHeight : null, child: child(px)),
        ),
      );
    });

/// What the admin adds or moves on the canvas.
sealed class DesignerTool {
  const DesignerTool();

  /// The tool's name in the canvas hint ("email", "addresses").
  String get name;

  /// What is placed, for the rule of DS3.8.
  Placing get placing;

  /// Everything placed: one, or each piece of a selection (DS4.13).
  List<Placing> get placings => [placing];
}

/// A field of the form's entity becomes an Input (DS4.1); a field behind a
/// link (`nationality.callingCode`, opened with ›) a display piece, a Field
/// with path and label (FD46 A, DS4.18).
class AddField extends DesignerTool {
  const AddField(this.path, this.field);

  /// The binding path (`email`, `nationality.callingCode`).
  final String path;
  final BindingCompletion field;

  /// A value of a linked record: a read-only display piece.
  bool get linked => path.contains('.');

  @override
  String get name => path;

  @override
  Placing get placing => Placing(kind: linked ? 'Field' : inputKind, label: linked ? 'Field $path' : 'Input $path');
}

/// A reverse link becomes an empty, editable Table with its link and row
/// form (DS4.1, FD42 A).
class AddReverseLink extends DesignerTool {
  const AddReverseLink(this.link);

  final ReverseLink link;

  @override
  String get name => link.suggestedCode;

  @override
  Placing get placing => Placing(kind: tableKind, label: 'Table ${link.suggestedCode}');
}

/// A kind of the Pieces tab becomes an empty piece.
class AddKind extends DesignerTool {
  const AddKind(this.kind);

  final String kind;

  @override
  String get name => kindLabel(kind);

  @override
  Placing get placing => Placing(kind: kind, label: 'A new ${kindLabel(kind)}');
}

/// Pieces of the form dragged to another place (DS4.2); a list from the
/// start (D3's selection moves several).
class MovePiece extends DesignerTool {
  /// [box] dragged; with [boxes] (a selection, in tree order) all of them.
  MovePiece(this.box, {List<DesignerBox>? boxes})
      : boxes = boxes ?? [box],
        ids = [for (final b in boxes ?? [box]) b.id!];

  final DesignerBox box;

  /// The pieces moved, in tree order.
  final List<DesignerBox> boxes;
  final List<int> ids;

  String get code => box.code;

  @override
  String get name => box.code;

  @override
  Placing get placing => Placing(
      kind: box.kind,
      label: box.isInput && box.label != null && box.label!.isNotEmpty ? box.label! : '${kindLabel(box.kind)} ${box.code}',
      moving: box,
      actionType: box.actionType);

  @override
  List<Placing> get placings => [
        for (final b in boxes)
          Placing(kind: b.kind, label: '${kindLabel(b.kind)} ${b.code}', moving: b, actionType: b.actionType),
      ];
}

/// The canvas of [form].
class DesignerCanvas extends StatefulWidget {
  const DesignerCanvas({
    super.key,
    required this.form,
    this.selectedId,
    this.tool,
    this.verdicts = const {},
    this.dragging = false,
    this.flash,
    this.hidden = const {},
    required this.onSelect,
    required this.onPlace,
    required this.onRefuse,
    required this.onPlus,
    required this.onMoveColumn,
    this.onDragStart,
    this.onDragEnd,
    this.onMenu,
    this.width = DesignerWidth.desktop,
    this.openPages = const {},
    this.onOpenPage,
    this.selectedIds = const {},
    this.onSelectMore,
    this.onHints,
    this.onOpenForm,
    this.notDrawn = const {},
    this.onFormMenu,
    this.checks = const {},
  });

  /// The "please check" marks after a paste (code → red, the words; DS4.12, D4b).
  final Map<String, (bool, String)> checks;

  /// The right-click menu of the form itself at [position] (global; D4b).
  final void Function(Offset position)? onFormMenu;

  /// A double-click on inline forms opens the embedded form [code] (DS4.21, D4b).
  final void Function(String code)? onOpenForm;

  /// The pieces of this form not drawn where it is shown as inline forms
  /// (code → "contact: not drawn in phones (contactForm)"; DS4.11, D4b).
  final Map<String, String> notDrawn;

  final DesignerForm form;

  /// The selected node (a piece or a column), shared with the tree.
  final int? selectedId;

  /// The active tool (pick and click) or the dragged thing; null: none.
  final DesignerTool? tool;

  /// The verdict of every slot for [tool], computed once (DS3.8).
  final Map<DesignerSlot, PlaceVerdict> verdicts;

  /// Something is being dragged (the edges scroll).
  final bool dragging;

  /// The test id of a place that was just refused (flashes red).
  final String? flash;

  /// The codes of the pieces hidden for the chosen record (dimmed, FD4 C).
  final Set<String> hidden;

  final void Function(int id) onSelect;

  /// [tool] goes to place [index] of [slot].
  final void Function(DesignerTool tool, DesignerSlot slot, int index) onPlace;

  /// A drop or click on a red place: [reason], the place's test id.
  final void Function(String reason, String placeId) onRefuse;

  /// The ＋ handle (or a click on a quiet place) at [index] of [slot].
  final void Function(DesignerSlot slot, int index) onPlus;

  /// Column [columnId] of Table [tableId] moves to [position] among its columns.
  final void Function(int tableId, int columnId, int position) onMoveColumn;

  final void Function(DesignerTool tool)? onDragStart;
  final VoidCallback? onDragEnd;

  /// The right-click menu of a box at [position] (global).
  final void Function(DesignerBox box, Offset position)? onMenu;

  /// The chosen width class (DS3.11): the canvas is drawn at its width.
  final DesignerWidth width;

  /// The open page of each bar (Tabs or Wizard code → page code, DS3.10);
  /// the page holding the selection is open in any case.
  final Map<String, String> openPages;

  /// Opens page [page] of bar [bar]: a header clicked, or held over while
  /// dragging (DS3.10).
  final void Function(String bar, String page)? onOpenPage;

  /// The selected pieces (several while a selection is made, DS4.13).
  final Set<int> selectedIds;

  /// Ctrl+click ([range] false) or Shift+click on piece [id].
  final void Function(int id, bool range)? onSelectMore;

  /// A handle was released (DS4.6): hint [name] (`stretch`, `columnSpan`) of
  /// [box] to [value] (null: removed, the default).
  final void Function(DesignerBox box, String name, int? value)? onHints;

  @override
  State<DesignerCanvas> createState() => _DesignerCanvasState();
}

/// When the pointer last went up on an inline forms' box (code → time);
/// outside the state, which a selection may rebuild between the clicks.
final Map<String, DateTime> _lastUp = {};

class _DesignerCanvasState extends State<DesignerCanvas> {
  final ScrollController _scroll = ScrollController();
  Timer? _edge;

  /// Holding a dragged thing over a page header opens that page after
  /// [hoverDelay] (DS3.10; builder choice of phase D3b).
  Timer? _hover;
  String? _hoverPage;

  /// How long a dragged thing is held over a header before its page opens.
  static const hoverDelay = Duration(milliseconds: 600);

  @override
  void didUpdateWidget(DesignerCanvas old) {
    super.didUpdateWidget(old);
    if (!widget.dragging) {
      _stopEdge();
      _stopHover();
    }
  }

  @override
  void dispose() {
    _stopEdge();
    _hover?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _stopHover() {
    _hover?.cancel();
    _hover = null;
    _hoverPage = null;
  }

  void _stopEdge() {
    _edge?.cancel();
    _edge = null;
  }

  /// Scrolls by [step] every 50 ms while the pointer stays in an edge zone.
  void _startEdge(double step) {
    if (_edge != null) return;
    _edge = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!_scroll.hasClients) return;
      final p = _scroll.position;
      final to = (p.pixels + step).clamp(p.minScrollExtent, p.maxScrollExtent);
      if (to == p.pixels) return;
      _scroll.jumpTo(to);
    });
  }

  Widget _edgeZone(bool top) => DragTarget<Object>(
        onWillAcceptWithDetails: (_) {
          _startEdge(top ? -24 : 24);
          return false;
        },
        onMove: (_) => _startEdge(top ? -24 : 24),
        onLeave: (_) => _stopEdge(),
        builder: (context, _, __) => testId(
          'designer.edge.${top ? 'top' : 'bottom'}',
          Container(
            height: 40,
            color: Colors.blue.withValues(alpha: 0.04),
          ),
        ),
      );

  DesignerCanvas get w => widget;

  @override
  Widget build(BuildContext context) {
    final form = w.form;
    final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Flexible(
          child: testId(
            'designer.form',
            GestureDetector(
              onSecondaryTapDown: w.onFormMenu == null ? null : (d) => w.onFormMenu!(d.globalPosition),
              child: InkWell(
              onTap: () => w.onSelect(form.id),
              child: Text('Form ${form.code}${form.label == null ? '' : ' · ${form.label}'}',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
            ),
            ),
          ),
        ),
        if (form.fillsWindow)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: testId('designer.form.height',
                Text('fills the window', style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade600))),
          ),
      ]),
      if (form.entity != null) Text('entity ${form.entity}', style: TextStyle(fontSize: 11, color: Colors.grey.shade700)),
      const SizedBox(height: 8),
      for (final s in form.slots) Padding(padding: const EdgeInsets.only(bottom: 6), child: _slot(s, top: true)),
      _formActions(form),
      if (w.tool != null && !w.dragging && w.tool is! MovePiece)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: testId(
            'designer.toolHint',
            Text('Click a blue place to add ${w.tool!.name}; Esc ends the tool.',
                style: TextStyle(fontSize: 12, color: Colors.blue.shade800)),
          ),
        ),
    ]);
    final scroll = atDesignerWidth(
      w.width,
      (px) => SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.all(16),
        child: body,
      ),
    );
    return Stack(children: [
      Positioned.fill(child: scroll),
      if (w.dragging) ...[
        Positioned(top: 0, left: 0, right: 0, child: _edgeZone(true)),
        Positioned(bottom: 0, left: 0, right: 0, child: _edgeZone(false)),
      ],
    ]);
  }

  Widget _formActions(DesignerForm form) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: testId(
          'designer.slot.${form.code}_actions',
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, runSpacing: 4, children: [
            Text('· actions', style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade600, fontStyle: FontStyle.italic)),
            for (final g in form.actions) _ghost(g),
          ]),
        ),
      );

  Widget _ghost(DesignerGhost g) => testId(
        g.testId,
        Tooltip(
          message: '${g.text} · drawn from the flags of ${g.ownerCode}: click to change them',
          child: InkWell(
            onTap: g.ownerId == null ? null : () => w.onSelect(g.ownerId!),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: BorderRadius.circular(3),
              ),
              child: Text(g.text,
                  style: TextStyle(fontSize: 11, color: g.on ? Colors.grey.shade600 : Colors.grey.shade400, fontStyle: FontStyle.italic)),
            ),
          ),
        ),
      );

  /// One slot: a frame with its tag, its places and pieces, its ghosts.
  Widget _slot(DesignerSlot s, {bool top = false}) {
    final children = <Widget>[_arranged(s)];
    if (s.ghosts.isNotEmpty) {
      children.add(Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Wrap(spacing: 6, runSpacing: 4, children: [for (final g in s.ghosts) _ghost(g)]),
      ));
    }
    return testId(
      top && s.formContent ? 'designer.slot.content' : 'designer.slot.${s.code}${s.children ? '.children' : ''}',
      Container(
        padding: const EdgeInsets.fromLTRB(8, 2, 8, 4),
        decoration: BoxDecoration(
          border: Border.all(color: s.children ? Colors.blueGrey.shade100 : Colors.blueGrey.shade200),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(top ? '· ${s.name}${s.layout == null ? '' : ' (${s.layout})'}' : s.tag,
              style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade600, fontStyle: FontStyle.italic)),
          ...children,
        ]),
      ),
    );
  }

  /// The pieces of slot [s] in its layout (DS4.6, phase D3b), at the width
  /// class of the slot's own width (compact below 600 px, as the form view):
  /// an HBox side by side by share (stacked when compact unless it keeps
  /// them in one line), a Grid in rows by its columns and the spans (the
  /// shared placement [placeGrid]), a VBox and a FormLayout stacked. In a row
  /// the places are thin vertical bars between the cells, by index.
  Widget _arranged(DesignerSlot s) {
    final pieces = s.pieces;
    // a form content holding a Wizard draws no place beside it (D2-11)
    final places = !s.holdsWizard;
    Widget stacked() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < pieces.length; i++) ...[
            if (places) _place(s, i),
            _box(pieces[i]),
          ],
          if (places) _place(s, pieces.length, empty: pieces.isEmpty),
        ]);
    final layout = s.layout;
    if (pieces.isEmpty || (layout != 'HBoxLayout' && layout != 'GridLayout')) return stacked();
    return LayoutBuilder(builder: (context, c) {
      final compact = c.hasBoundedWidth && c.maxWidth < kCompactWidth;
      if (layout == 'HBoxLayout') {
        if (compact && !s.keepInOneLine) return stacked();
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < pieces.length; i++) ...[
            if (places) _place(s, i, vertical: true),
            Expanded(flex: pieces[i].stretch > 0 ? pieces[i].stretch : 1, child: _box(pieces[i])),
          ],
          if (places) _place(s, pieces.length, vertical: true),
        ]);
      }
      final columns = compact ? s.columnsWhenCompact : s.columns;
      if (columns <= 1) return stacked();
      final weights = columnWeightsOf(compact ? const [] : s.columnWeights, columns);
      final rows = gridRows(placeGrid([for (final p in pieces) p.columnSpan], columns));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var r = 0; r < rows.length; r++)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final cell in rows[r]) ...[
              if (places) _place(s, cell.index, vertical: true),
              Expanded(
                flex: weights.sublist(cell.column, cell.column + cell.span).fold(0, (a, b) => a + b),
                child: LayoutBuilder(builder: (context, c) {
                  _cellWidths[pieces[cell.index].id] = c.maxWidth;
                  return _box(pieces[cell.index]);
                }),
              ),
            ],
            if (places && r == rows.length - 1) _place(s, pieces.length, vertical: true),
            // a row that leaves columns free keeps their width
            if (rows[r].last.column + rows[r].last.span < columns)
              Spacer(flex: weights.sublist(rows[r].last.column + rows[r].last.span).fold(0, (a, b) => a + b)),
          ]),
      ]);
    });
  }

  Widget _place(DesignerSlot s, int index, {bool empty = false, bool vertical = false}) {
    final id = '${s.gapId}.$index';
    final tool = w.tool;
    return _Gap(
      key: ValueKey(id),
      id: id,
      slot: s,
      index: index,
      empty: empty,
      vertical: vertical,
      tool: tool,
      verdict: tool == null ? null : w.verdicts[s],
      flash: w.flash == id,
      onPlace: w.onPlace,
      onRefuse: w.onRefuse,
      onPlus: w.onPlus,
    );
  }

  /// A click on box [id]: Ctrl or Shift extend the selection (DS4.13).
  void _tap(int id) {
    final keyboard = HardwareKeyboard.instance;
    final more = keyboard.isControlPressed || keyboard.isMetaPressed;
    if (w.onSelectMore != null && (more || keyboard.isShiftPressed)) {
      w.onSelectMore!(id, !more);
    } else {
      w.onSelect(id);
    }
  }

  Widget _box(DesignerBox b) {
    final selected = b.id != null && (b.id == w.selectedId || w.selectedIds.length > 1 && w.selectedIds.contains(b.id));
    final isHidden = w.hidden.contains(b.code);
    final check = w.checks[b.code];
    final border = b.broken || (check != null && check.$1)
        ? Colors.red.shade400
        : check != null
        ? Colors.amber.shade700
        : selected
            ? Colors.blue.shade600
            : Colors.grey.shade400;
    final header = Row(children: [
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
      ..._handles(b),
      if (b.badges.isNotEmpty)
        // the badges wrap on a narrow canvas (phone width, cells of a row)
        Flexible(
          child: Wrap(alignment: WrapAlignment.end, children: [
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
        ),
    ]);
    final card = Container(
      margin: const EdgeInsets.symmetric(vertical: 1),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: b.broken
            ? Colors.red.shade50
            : selected
                ? Colors.blue.shade50
                : b.isPage
                    ? Colors.blueGrey.shade50
                    : Colors.white,
        border: Border.all(color: border, width: selected ? 2 : 1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        b.isPage ? testId('designer.page.${b.code}', header) : header,
        if (b.subtitle.isNotEmpty)
          Text(b.subtitle, style: TextStyle(fontSize: 11, color: Colors.grey.shade700), overflow: TextOverflow.ellipsis),
        for (final p in b.problems)
          testId('designer.box.${b.code}.problem', Text(p, style: TextStyle(fontSize: 11, color: Colors.red.shade700))),
        // "please check" after a paste (DS4.12, D4b)
        if (check != null)
          testId('designer.box.${b.code}.check',
              Text(check.$2, style: TextStyle(fontSize: 11, color: check.$1 ? Colors.red.shade700 : Colors.amber.shade900))),
        // not drawn where this form is shown as inline forms (DS4.11, D4b)
        if (w.notDrawn[b.code] != null)
          testId('designer.box.${b.code}.notDrawn',
              Text(w.notDrawn[b.code]!, style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade700, fontStyle: FontStyle.italic))),
        // the embedded form drawn faintly inside inline forms (DS4.21, D4b)
        if (b.isFormRef && b.embedded.isNotEmpty) _embedded(b),
        // a select without its list (DS4.9, D4b): picked in the panel or made by "Create list"
        if (b.noList != null)
          testId('designer.box.${b.code}.noList',
              Text('⚠ ${b.noList}: pick a list in the panel or create one', style: TextStyle(fontSize: 11, color: Colors.orange.shade900))),
        if (b.isTable) _columns(b),
        if (isPageBar(b))
          Padding(padding: const EdgeInsets.only(top: 4), child: _pages(b))
        else
          for (final s in b.slots) Padding(padding: const EdgeInsets.only(top: 4), child: _slot(s)),
      ]),
    );
    Widget shown = Opacity(opacity: isHidden ? 0.45 : 1, child: card);
    shown = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: b.id == null ? null : () => _tap(b.id!),
      // inline forms: a double-click opens the embedded form (DS4.21, D4b)
      onSecondaryTapDown: b.id == null || w.onMenu == null
          ? null
          : (d) {
              // a right-click on a selected piece keeps the selection (DS4.13)
              if (!(w.selectedIds.length > 1 && w.selectedIds.contains(b.id))) w.onSelect(b.id!);
              w.onMenu!(b, d.globalPosition);
            },
      child: shown,
    );
    // every piece with a row moves (D2); a ghost never; a selected piece
    // drags the whole selection (FD55 A)
    if (b.id != null) {
      final several = w.selectedIds.length > 1 && w.selectedIds.contains(b.id);
      final tool = several
          ? MovePiece(b, boxes: [for (final x in w.form.allBoxes) if (x.id != null && w.selectedIds.contains(x.id)) x])
          : MovePiece(b);
      shown = Draggable<DesignerTool>(
        data: tool,
        onDragStarted: () => w.onDragStart?.call(tool),
        onDragEnd: (_) => w.onDragEnd?.call(),
        onDraggableCanceled: (_, __) => w.onDragEnd?.call(),
        feedback: Material(
          elevation: 4,
          child: Container(
            padding: const EdgeInsets.all(8),
            color: Colors.blue.shade50,
            child: Text(several ? '${tool.boxes.length} pieces' : b.title, style: const TextStyle(fontSize: 13)),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.3, child: card),
        child: shown,
      );
    }
    // inline forms: a double-click opens the embedded form (DS4.21, D4b).
    // A Listener besides onDoubleTap: in the browser the box's Draggable
    // keeps the double-tap recognizer from winning (found by the browser test)
    if (b.isFormRef && b.rowForm != null && w.onOpenForm != null) {
      shown = Listener(
        onPointerUp: (_) {
          final now = DateTime.now();
          final last = _lastUp[b.code];
          _lastUp[b.code] = now;
          if (last != null && now.difference(last) < const Duration(milliseconds: 400)) {
            _lastUp.remove(b.code);
            w.onOpenForm!(b.rowForm!);
          }
        },
        child: shown,
      );
    }
    return testId('designer.box.${b.code}', _Shown(selected: selected, child: shown));
  }

  /// The embedded form's pieces inside an inline forms' box, faint; the
  /// link's Input named "set by the server" (DS4.21, D4b).
  Widget _embedded(DesignerBox b) => testId(
        'designer.box.${b.code}.embedded',
        Opacity(
          opacity: 0.55,
          child: Container(
            margin: const EdgeInsets.only(top: 4),
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade300),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Wrap(spacing: 6, runSpacing: 4, children: [
              for (final p in b.embedded)
                testId(
                  'designer.box.${b.code}.embedded.${p.code}',
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    color: Colors.grey.shade100,
                    child: Text(
                      p.setByServer ? '${p.code}: set by the server' : '${p.title}${p.locked ? ' 🔒' : ''}',
                      style: TextStyle(
                          fontSize: 11,
                          fontStyle: p.setByServer ? FontStyle.italic : null),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      );

  /// The pages of a Tabs or a Wizard (DS3.10, phase D3b): a bar of headers
  /// with places between them and a ＋ after the last, then the open page
  /// only. At phone width the bar wraps and says what users see.
  Widget _pages(DesignerBox bar) {
    final slot = bar.slots.firstWhere((s) => s.holds == PlaceHolds.tabs || s.holds == PlaceHolds.steps,
        orElse: () => bar.slots.first);
    final pages = pagesOf(bar);
    final open = openPageOf(bar, w.selectedId, w.openPages);
    final steps = bar.kind == 'Wizard';
    final headers = <Widget>[
      for (var i = 0; i < pages.length; i++) ...[
        _place(slot, i, vertical: true),
        _pageHeader(bar, pages[i], i, identical(pages[i], open), steps),
      ],
      _place(slot, pages.length, vertical: true),
      testId(
        'designer.pagebar.${bar.code}.add',
        Tooltip(
          message: steps ? 'add a step' : 'add a tab',
          child: InkWell(
            onTap: () => w.onPlace(AddKind(steps ? 'Step' : 'Tab'), slot, pages.length),
            child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.add, size: 16)),
          ),
        ),
      ),
    ];
    final phone = w.width == DesignerWidth.phone;
    final index = open == null ? -1 : pages.indexOf(open);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      testId(
        'designer.pagebar.${bar.code}',
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          // the empty part of the bar selects the Tabs (or the Wizard)
          onTap: bar.id == null ? null : () => w.onSelect(bar.id!),
          child: Container(
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colors.blueGrey.shade200))),
            child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 2, children: headers),
          ),
        ),
      ),
      if (phone)
        testId(
          'designer.pagebar.${bar.code}.phone',
          Text(steps ? 'users see: Step ${index + 1} of ${pages.length}' : 'users see a dropdown here',
              style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade600, fontStyle: FontStyle.italic)),
        ),
      if (open != null)
        for (final s in open.slots) Padding(padding: const EdgeInsets.only(top: 4), child: _slot(s)),
    ]);
  }

  /// The header of [page] on its bar: label (its code in italics with ⚠
  /// without one), numbered for steps, the marks (dimmed 👁 when all its
  /// pieces are hidden for the record, "empty: not shown to users", a red dot
  /// for a problem inside). A click opens the page and selects it; it can be
  /// dragged along the bar; a dragged piece held over it opens the page, a
  /// drop on it puts the piece at the end of the page.
  Widget _pageHeader(DesignerBox bar, DesignerBox page, int index, bool open, bool step) {
    final marks = pageMarks(page, w.hidden);
    final selected = page.id != null && page.id == w.selectedId;
    final text = marks.noLabel ? page.code : page.label!;
    final content = page.slots.where((s) => s.holds == PlaceHolds.fields).firstOrNull;
    Widget header = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: selected ? Colors.blue.shade50 : null,
        border: Border(bottom: BorderSide(color: open ? Colors.blue.shade600 : Colors.transparent, width: 2)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (marks.hidden)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Tooltip(message: 'every piece hidden for this record', child: const Icon(Icons.visibility_off, size: 13)),
          ),
        Text('${step ? '${index + 1} ' : ''}$text',
            style: TextStyle(
                fontSize: 13,
                fontStyle: marks.noLabel ? FontStyle.italic : FontStyle.normal,
                fontWeight: open ? FontWeight.w600 : FontWeight.normal)),
        if (marks.noLabel)
          testId(
            'designer.page.${page.code}.noLabel',
            Tooltip(
              message: 'no label: users see the code',
              child: Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Icon(Icons.warning_amber_rounded, size: 14, color: Colors.amber.shade800)),
            ),
          ),
        if (marks.problem)
          testId(
            'designer.page.${page.code}.problem',
            Padding(padding: const EdgeInsets.only(left: 4), child: Icon(Icons.circle, size: 8, color: Colors.red.shade600)),
          ),
        if (marks.empty)
          testId(
            'designer.page.${page.code}.empty',
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text('empty: not shown to users', style: TextStyle(fontSize: 10, color: Colors.grey.shade600)),
            ),
          ),
      ]),
    );
    header = Opacity(opacity: marks.hidden ? 0.45 : 1, child: header);
    header = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: page.id == null
          ? null
          : () {
              w.onOpenPage?.call(bar.code, page.code);
              w.onSelect(page.id!);
            },
      onSecondaryTapDown: page.id == null || w.onMenu == null
          ? null
          : (d) {
              w.onSelect(page.id!);
              w.onMenu!(page, d.globalPosition);
            },
      child: header,
    );
    if (page.id != null) {
      final tool = MovePiece(page);
      header = Draggable<DesignerTool>(
        data: tool,
        onDragStarted: () => w.onDragStart?.call(tool),
        onDragEnd: (_) => w.onDragEnd?.call(),
        onDraggableCanceled: (_, __) => w.onDragEnd?.call(),
        feedback: Material(
          elevation: 4,
          child: Container(padding: const EdgeInsets.all(8), color: Colors.blue.shade50, child: Text(text)),
        ),
        child: header,
      );
    }
    // a piece held over the header opens the page; dropped, it goes to its end
    final drawn = header;
    header = DragTarget<DesignerTool>(
      onWillAcceptWithDetails: (d) {
        final t = d.data;
        if (t is MovePiece && t.box.isPage) return false;
        if (!open && _hoverPage != page.code) {
          _hover?.cancel();
          _hoverPage = page.code;
          _hover = Timer(hoverDelay, () {
            if (mounted && _hoverPage == page.code) w.onOpenPage?.call(bar.code, page.code);
          });
        }
        return content != null;
      },
      onLeave: (_) {
        if (_hoverPage == page.code) _stopHover();
      },
      onAcceptWithDetails: (d) {
        _stopHover();
        if (content == null) return;
        final v = placeVerdict(content, d.data.placing);
        if (v.ok) {
          w.onPlace(d.data, content, content.pieces.length);
        } else {
          w.onRefuse(v.reason ?? 'not here', 'designer.page.${page.code}');
        }
      },
      builder: (context, candidates, _) => Container(
        decoration: candidates.isEmpty
            ? null
            : BoxDecoration(color: Colors.blue.shade100, borderRadius: BorderRadius.circular(3)),
        child: drawn,
      ),
    );
    return testId('designer.page.${page.code}', header);
  }

  /// The handles of [b] (DS4.6): share, height share, span.
  List<Widget> _handles(DesignerBox b) {
    final onHints = w.onHints;
    if (onHints == null) return const [];
    final h = handlesOf(w.form, b);
    final share = b.stretch > 0 ? b.stretch : 1;
    return [
      if (h.width)
        HandleBadge(
          id: 'designer.box.${b.code}.width',
          text: 'width $share',
          tooltip: 'its share of the row: click for ${nextShare(share)}',
          onTap: () => onHints(b, 'stretch', nextShare(share) == 1 ? null : nextShare(share)),
        ),
      if (h.height)
        HandleBadge(
          id: 'designer.box.${b.code}.height',
          text: 'height $share',
          tooltip: "its share of the window's height: click for ${nextShare(share)}",
          onTap: () => onHints(b, 'stretch', nextShare(share) == 1 ? null : nextShare(share)),
        ),
      if (h.spanOf != null)
        SpanHandle(
          id: 'designer.box.${b.code}.span',
          span: b.columnSpan.clamp(1, h.spanOf!),
          columns: h.spanOf!,
          columnWidth: () => (_cellWidths[b.id] ?? 0) / b.columnSpan.clamp(1, h.spanOf!),
          onSpan: (n) => onHints(b, 'columnSpan', n == 1 ? null : n),
        ),
    ];
  }

  /// The width of each grid cell by its piece's id (the span handle snaps by it).
  final Map<int?, double> _cellWidths = {};

  /// A Table's columns as header boxes, reordered by dragging (DS4.16).
  Widget _columns(DesignerBox table) {
    final cols = table.columns;
    Widget target(int position) => DragTarget<int>(
          onWillAcceptWithDetails: (d) => cols.any((c) => c.id == d.data),
          onAcceptWithDetails: (d) {
            final from = cols.indexWhere((c) => c.id == d.data);
            final to = position > from ? position - 1 : position;
            if (from >= 0 && to != from && table.id != null) w.onMoveColumn(table.id!, d.data, to);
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
        if (cols.isEmpty)
          testId('designer.box.${table.code}.noColumns',
              Text('no columns yet – add them from the Fields tab', style: TextStyle(fontSize: 11, color: Colors.grey.shade600))),
      ]),
    );
  }

  Widget _column(DesignerColumn c) {
    final selected = c.id != null && c.id == w.selectedId;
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
        child: GestureDetector(onTap: () => w.onSelect(c.id!), child: chip),
      ),
    );
  }
}

/// Scrolls its box into view when it becomes selected (a selection made in
/// the tree; the browser tests select there first).
class _Shown extends StatefulWidget {
  const _Shown({required this.selected, required this.child});

  final bool selected;
  final Widget child;

  @override
  State<_Shown> createState() => _ShownState();
}

class _ShownState extends State<_Shown> {
  Timer? _again;

  @override
  void initState() {
    super.initState();
    if (widget.selected) _show();
  }

  @override
  void didUpdateWidget(_Shown old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) _show();
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  void _show() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensure());
    // once more when the canvas has settled (banners, the sidebar's lists
    // and the record's hidden pieces arrive after the first frame)
    _again?.cancel();
    _again = Timer(const Duration(milliseconds: 400), () {
      if (mounted && widget.selected) _ensure();
    });
  }

  void _ensure() {
    if (!mounted || Scrollable.maybeOf(context) == null) return;
    Scrollable.ensureVisible(context, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
    Scrollable.ensureVisible(context, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// A place in a slot (FD47 D): quiet (a thin line, a small ＋, the place's
/// name on hover) until a tool is active or something is dragged; then
/// blue where it fits (with the rule badge on the way), thin and red under
/// the pointer where it does not. At least 8 px high, so it can be clicked.
class _Gap extends StatefulWidget {
  const _Gap({
    super.key,
    required this.id,
    required this.slot,
    required this.index,
    required this.tool,
    required this.verdict,
    required this.flash,
    required this.onPlace,
    required this.onRefuse,
    required this.onPlus,
    this.empty = false,
    this.vertical = false,
  });

  final String id;
  final DesignerSlot slot;
  final int index;
  final DesignerTool? tool;
  final PlaceVerdict? verdict;
  final bool flash;
  final void Function(DesignerTool tool, DesignerSlot slot, int index) onPlace;
  final void Function(String reason, String placeId) onRefuse;
  final void Function(DesignerSlot slot, int index) onPlus;
  final bool empty;

  /// A thin vertical bar between the cells of a row or the headers of a bar
  /// (phase D3b); at least 8 px wide.
  final bool vertical;

  @override
  State<_Gap> createState() => _GapState();
}

class _GapState extends State<_Gap> {
  bool _hover = false;

  void _take(DesignerTool tool) {
    final v = widget.verdict ?? placeVerdict(widget.slot, tool.placing);
    if (v.ok) {
      widget.onPlace(tool, widget.slot, widget.index);
    } else {
      widget.onRefuse(v.reason ?? 'not here', widget.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tool = widget.tool;
    final v = widget.verdict;
    return DragTarget<DesignerTool>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (d) => _take(d.data),
      builder: (context, candidates, _) {
        final over = candidates.isNotEmpty || _hover;
        final active = tool != null && v != null;
        final fits = active && v.ok;
        final Color color;
        final double height;
        if (widget.flash || (active && !v.ok && over)) {
          color = Colors.red.shade400;
          height = 8;
        } else if (fits) {
          color = over ? Colors.blue.shade600 : Colors.blue.shade100;
          height = widget.empty ? 30 : 20;
        } else {
          color = Colors.transparent;
          height = widget.empty ? 22 : 8;
        }
        if (widget.vertical) {
          final wide = fits ? (over ? 14.0 : 10.0) : 8.0;
          return MouseRegion(
            onEnter: (_) => setState(() => _hover = true),
            onExit: (_) => setState(() => _hover = false),
            child: Tooltip(
              message: active && !v.ok ? (v.reason ?? '') : widget.slot.place,
              waitDuration: const Duration(milliseconds: 600),
              child: testId(
                widget.id,
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: tool != null ? () => _take(tool) : null,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    width: wide,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        color: color == Colors.transparent && _hover ? Colors.grey.shade300 : color,
                        borderRadius: BorderRadius.circular(2)),
                  ),
                ),
              ),
            ),
          );
        }
        Widget? inner;
        if (fits && v.rule != null) {
          inner = Text('👁 ${v.rule}', style: TextStyle(fontSize: 10, color: over ? Colors.white : Colors.blue.shade900));
        } else if (!active) {
          inner = Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Expanded(child: Container(height: 1, color: _hover ? Colors.grey.shade500 : Colors.grey.shade200)),
            Opacity(
              opacity: _hover ? 1 : 0.35,
              child: testId('${widget.id}.plus',
                  InkWell(onTap: () => widget.onPlus(widget.slot, widget.index), child: const Icon(Icons.add_circle_outline, size: 10))),
            ),
            if (widget.empty)
              Flexible(
                flex: 4,
                child: Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Text(widget.slot.formContent ? '+ add to content' : widget.slot.tag,
                      overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: Colors.grey.shade500)),
                ),
              ),
            Expanded(child: Container(height: 1, color: _hover ? Colors.grey.shade500 : Colors.grey.shade200)),
          ]);
        }
        final bar = AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: height,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
          child: inner,
        );
        return MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: Tooltip(
            message: active && !v.ok ? (v.reason ?? '') : widget.slot.place,
            waitDuration: const Duration(milliseconds: 600),
            child: testId(
              widget.id,
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: tool != null ? () => _take(tool) : () => widget.onPlus(widget.slot, widget.index),
                child: bar,
              ),
            ),
          ),
        );
      },
    );
  }
}
