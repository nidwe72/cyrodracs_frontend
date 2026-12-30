import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../backend_url.dart';

import '../../core/display.dart';
import '../../core/rendered.dart';
import '../../theme/field_colors.dart';
import '../display/alert_widget.dart';
import '../display/tone_marks.dart';
import 'icon_names.dart';
import 'rendered_text.dart';

/// Draws one rendered value with its blocks (renderables.md RN1.1, RN2.2,
/// RN2.9, RN8; phase 1b-1): the transport JSON in a [RenderContext].
///
/// * No tree, a tree of text only, a tree with a kind this library does not
///   know (a newer server) or context [RenderContext.plain]: exactly
///   [RenderedText] (the fallback is for the whole tree).
/// * Otherwise the tree (see [FilledPainter]): the root's layout (by
///   default side by side, RN1), text runs as [Text] in the ambient style,
///   the display leaves Badge, Chip and StatusDot in the looks of today's
///   form display elements (`lib/widgets/display/tone_marks.dart`), Boxes
///   with their HBox/VBoxLayout, Stretch and Spacing (phase 1b-2); an Each
///   and its empty slot EachEmpty (phase 1b-4) are containers drawn like a
///   Box: the items (chips, lines or one text run, "+2 more" as a run) by
///   the Each's layout, by default a row that wraps on a page.
/// * Phase R2A (RN14): a GridLayout places its `cell` nodes by their row,
///   column and span (columns by their weights); a Group draws its frame
///   (card: an outlined surface whose top edge is the 4 px tone strip;
///   line: a rule under the title; none), its title in the strong text
///   colour and, when collapsible, a fold arrow; an Alert is a box in the
///   tone's fill with the tone's icon (`AlertWidget.iconOf`), title and
///   content in the tone's "on" colour; a Separator is a 1 px line in the
///   card border colour across its parent's direction.
///   In a cell a Group is its content on the line and an Alert its tone's
///   icon and content (the server melts both, P77 A); a grid is one line.
/// * Phase R2B (RN14.6–RN14.8, RN14.3): a `run` node draws its spans on one
///   baseline in the styles of their roles ([FilledPainter.roleStyle]:
///   title in the type token `title` and the strong text colour, caption
///   in `small` and the secondary text colour, body the place's style); an
///   Icon is the Material icon of its name ([rendererIcons]) in its size,
///   in the tone's fill colour when it has a tone; an Image loads its URL
///   with the web fallback strategy, in its size and shape, a grey box when
///   empty (keepSpace) and the `broken_image` placeholder when it has no URL
///   (refused by the server) or does not load; a FormLayout draws its `row`
///   nodes as a label column (secondary text colour) and the values, "–"
///   (quiet colour, read as "empty") for an empty row; a row with
///   `spanBothColumns` takes the whole width.
/// * Context [RenderContext.cell]: one line (RN4). Since phase R2B the
///   whole line flows as **one** text ([FilledPainter.cellLine], fix 4a of
///   the 2a review): the runs, labels and words of melted Groups, Alerts
///   and form rows follow each other with the layout's gap, blocks (chips,
///   badges, icons, images) keep their size inside the line, and only the
///   end of the line is cut with "…". A line with a Stretch keeps the row
///   of segments of phase 1b-2. Context [RenderContext.page]: layouts as
///   configured, runs may wrap.
///
/// Since phase 1b-8 (the places switch, RN11) the list and table cells of
/// renderer columns draw it (`RenderedCell`), the renderer playground and
/// the tree editor's preview too.
class RenderedView extends StatelessWidget {
  /// Draws [value] in [context].
  const RenderedView(this.value, {super.key, this.context = RenderContext.cell, this.highlight, this.adaptive = false});

  /// Draws the transport [json] (read by [RenderedValue.fromJson]) in [context].
  RenderedView.fromJson(Object? json,
      {Key? key, RenderContext context = RenderContext.cell, String? highlight, bool adaptive = false})
      : this(RenderedValue.fromJson(json), key: key, context: context, highlight: highlight, adaptive: adaptive);

  /// Whether the drawing follows the width class of its container (phase
  /// 3-9, renderables.md RN4, P11 A, P22 A; context page only): below
  /// [kCompactWidth] an HBoxLayout stacks unless it keeps its children in one
  /// line, a GridLayout uses its columns when compact, a FormLayout puts its
  /// labels above the values. On in forms (their display pieces); the other
  /// places (the playground, cards, the editor's preview) keep their look
  /// until they are switched on.
  final bool adaptive;

  /// The rendered value.
  final RenderedValue value;

  /// Where the value is drawn.
  final RenderContext context;

  /// A piece's code to outline (the tree editor's preview, renderables.md
  /// RN7.3, parley P131 A; phase 1b-6): every node of a tree sent with the
  /// trace whose `pieces` name it gets a blue outline, every span a blue
  /// underline on a light blue ground; null: nothing is outlined.
  final String? highlight;

  @override
  Widget build(BuildContext context) {
    final tree = value.drawableTree;
    if (tree == null || this.context == RenderContext.plain) return RenderedText(value, context: this.context);
    return LayoutBuilder(
      builder: (context, constraints) =>
          FilledPainter(context, this.context,
                  boundedWidth: constraints.hasBoundedWidth,
                  // the width class of the nearest container (renderables.md RN4,
                  // P11 A, P22 A; phase 3-9): compact below 600 px, never in a cell
                  compact: adaptive &&
                      this.context == RenderContext.page &&
                      constraints.hasBoundedWidth &&
                      constraints.maxWidth < kCompactWidth,
                  highlight: highlight)
              .root(tree),
    );
  }
}

/// Turns filled nodes into widgets (one per kind, RN1.1). Only for trees
/// whose kinds are all in [FilledNode.knownKinds].
///
/// Containers (the root, a Box) draw their value `layout` (RN4, phase
/// 1b-2): an HBoxLayout as a [Row] (a [Wrap] when it wraps, in a page), a
/// VBoxLayout as a [Column]; spacing and margins are the token steps of the
/// named sizes (none 0, extraSmall 4, small 8, medium 16, large 24). In
/// context [RenderContext.cell] every layout is one line: drawn as a row,
/// without margins and wrapping. A Stretch splits a row into segments that
/// are spread to both ends (Flutter's `spaceBetween`, the same as Qt's
/// stretch for one Stretch or equal ones); a block's hint `stretch` makes it
/// [Expanded] with that flex; a hint `alignment` places it across the
/// direction. Free space exists only where the parent bounds the direction
/// (P12 A): elsewhere stretches take nothing.
class FilledPainter {
  /// A painter below [buildContext] for [renderContext]; [boundedWidth]
  /// false (an unbounded row) draws runs without flexing.
  FilledPainter(this.buildContext, this.renderContext,
      {this.boundedWidth = true, this.onTone = false, this.highlight, this.compact = false});

  /// The container is compact (below [kCompactWidth], context page only;
  /// phase 3-9, renderables.md RN4, P11 A): an HBoxLayout stacks its
  /// children unless it keeps them in one line, a GridLayout uses its
  /// columns when compact (1 by default), a FormLayout puts its labels above
  /// the values.
  final bool compact;

  /// The piece code to outline ([RenderedView.highlight]); a marked node's
  /// inside is painted without it, so outlines do not nest.
  final String? highlight;

  /// The colour of the outline of [highlight]: the theme's accent.
  Color get highlightColor => FieldColors.of(buildContext).accent;

  bool _marked(FilledNode n) => highlight != null && (n.pieces?.contains(highlight) ?? false);

  FilledPainter get _plain =>
      FilledPainter(buildContext, renderContext, boundedWidth: boundedWidth, onTone: onTone, compact: compact);

  Widget _outline(Widget child) => Container(
        key: const ValueKey('rendered.highlight'),
        decoration: BoxDecoration(border: Border.all(color: highlightColor, width: 2)),
        child: child,
      );

  /// The context of the widget that paints (theme, tokens).
  final BuildContext buildContext;

  /// Where the value is drawn.
  final RenderContext renderContext;

  /// Whether the width is bounded, so runs may shrink and wrap.
  final bool boundedWidth;

  /// The text stands on a tone's fill (an Alert's box): roles keep the
  /// ambient "on" colour and change only size and weight.
  final bool onTone;

  bool get _cell => renderContext == RenderContext.cell;

  /// Blocks that hold runs and may shrink in a bounded row like a run.
  static const _containerKinds = {
    'Box', 'Each', 'EachEmpty', 'cell', 'Group', 'GroupTitle', 'GroupContent', 'Alert', 'AlertTitle', 'AlertContent', //
    'run', 'row', //
  };

  /// The token step of a named size (RN4); unknown names are none.
  double size(Object? name) {
    final s = FieldColors.of(buildContext).spacing;
    return switch (name) {
      'extraSmall' => s.extraSmall,
      'small' => s.small,
      'medium' => s.medium,
      'large' => s.large,
      _ => 0,
    };
  }

  /// The root: its layout (the default HBoxLayout when it sends none); in a
  /// cell one flowing line ([cellLine]) where it can be one.
  Widget root(FilledNode node) =>
      (_cell && !_hasTable(node) ? cellLine(node) : null) ?? container(node, bounded: boundedWidth);

  /// True when an Each shown as a table stands in the tree (phase 3-8): a
  /// cell then draws the tree's layout, the table with its rows (the list
  /// row grows, P41 A), not one flowing line.
  bool _hasTable(FilledNode n) =>
      (n.kind == 'Each' && n.values['showAs'] == 'table') ||
      n.children.any((c) => c is FilledNode && _hasTable(c));

  /// An Each shown as a read-only table (renderables.md RN2.8, P28 A, P41 A;
  /// phase 3-8): a header row with the columns' headers (small, secondary),
  /// a row per item, a cell per column; every line [kNestedTableLine] high
  /// and one line long (cut with "…"), the more words in a last line; no
  /// rows: its empty slot. Columns take their content's width.
  Widget _eachTable(FilledNode n) {
    final colors = FieldColors.of(buildContext);
    final rows = [for (final c in n.children) if (c is FilledNode && c.kind == 'tableRow') c];
    if (rows.isEmpty) {
      final empty = _slot(n, 'EachEmpty');
      return empty == null ? const SizedBox.shrink() : container(empty, bounded: false);
    }
    final small = TextStyle(fontSize: colors.type.small, color: colors.secondaryText);
    Widget line(Widget w) => SizedBox(
        height: kNestedTableLine,
        child: Padding(
            padding: EdgeInsetsDirectional.only(end: colors.spacing.medium),
            child: Align(alignment: AlignmentDirectional.centerStart, child: w)));
    final columns = (n.values['columns'] as List?) ?? const [];
    final width = columns.isEmpty ? 1 : columns.length;
    final painter = FilledPainter(buildContext, RenderContext.cell, boundedWidth: false, highlight: highlight);
    final table = Table(
      defaultColumnWidth: const IntrinsicColumnWidth(),
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        if (columns.isNotEmpty)
          TableRow(children: [
            for (final c in columns)
              line(Text('${(c as Map)['header'] ?? ''}',
                  style: small.copyWith(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis)),
          ]),
        for (final r in rows)
          TableRow(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: colors.quietText.withValues(alpha: 0.25)))),
            children: [
              for (var i = 0; i < width; i++)
                line(i < r.children.length && r.children[i] is FilledNode
                    ? painter.container(r.children[i] as FilledNode, bounded: false)
                    : const SizedBox.shrink()),
            ],
          ),
      ],
    );
    final more = n.stringValue('more');
    return ClipRect(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        table,
        if (more != null) SizedBox(height: kNestedTableLine, child: Text(more, style: small, maxLines: 1)),
      ]),
    );
  }

  /// The style of a text role (renderables.md RN14.7, phase R2B): title in
  /// the type token `title`, medium weight, the strong text colour; caption
  /// in `small` and the secondary text colour; body (null) the place's own
  /// style. On a tone's fill ([onTone]) the colour stays the ambient one.
  TextStyle? roleStyle(String? role) {
    final colors = FieldColors.of(buildContext);
    return switch (role) {
      'title' => TextStyle(
          fontSize: colors.type.title, fontWeight: FontWeight.w500, color: onTone ? null : colors.strongText),
      'caption' => TextStyle(fontSize: colors.type.small, color: onTone ? null : colors.secondaryText),
      _ => null,
    };
  }

  List<InlineSpan> _spansOf(FilledNode run) {
    final traced = highlight == null ? const <List<String>?>[] : run.spanPieces;
    return [
      for (var i = 0; i < run.spans.length; i++)
        TextSpan(
          text: run.spans[i].text,
          style: i < traced.length && (traced[i]?.contains(highlight) ?? false)
              ? (roleStyle(run.spans[i].role) ?? const TextStyle()).copyWith(
                  backgroundColor: highlightColor.withValues(alpha: 0.2),
                  decoration: TextDecoration.underline,
                  decorationColor: highlightColor,
                  decorationThickness: 2)
              : roleStyle(run.spans[i].role),
        ),
    ];
  }

  /// The pixel size of a picture size (RN14.6, P80 A): icon 24, small 40,
  /// medium 96, large 240; in a cell capped at 40 (the 44 px row).
  double pictureSize(Object? name, {double fallback = 24}) {
    final px = switch (name) { 'icon' => 24.0, 'small' => 40.0, 'medium' => 96.0, 'large' => 240.0, _ => fallback };
    return _cell && px > 40 ? 40 : px;
  }

  /// True when a node of the tree places a Stretch (a kind or a hint): that
  /// line keeps its row of segments in a cell (phase 1b-2).
  bool _hasStretch(FilledNode n) =>
      n.kind == 'Stretch' ||
      (n.hints?['stretch'] is int && (n.hints!['stretch'] as int) > 0) ||
      n.children.any((c) => c is FilledNode && _hasStretch(c));

  /// The whole tree as one flowing line for a cell (fix 4a of the 2a review,
  /// phase R2B): the parts follow each other in tree order with their
  /// layout's gap; everything up to the last text flows as **one** text
  /// whose end is cut with "…" (blocks between texts keep their size inside
  /// it); the blocks after the last text (chips, badges) keep their size and
  /// follow the text, cut at the cell's edge when they do not fit (as 1b-4
  /// decided for chips). Null when the tree places a Stretch.
  Widget? cellLine(FilledNode root) {
    if (_hasStretch(root)) return null;
    final spans = <InlineSpan>[];
    _inline(root, spans);
    final lastText = spans.lastIndexWhere((s) => s is TextSpan);
    final text = spans.sublist(0, lastText + 1);
    final tail = [
      for (final s in spans.sublist(lastText + 1))
        if (s is WidgetSpan) s.child,
    ];
    while (tail.isNotEmpty && tail.first is SizedBox && (tail.first as SizedBox).child == null) {
      tail.removeAt(0); // the gap before the tail is the line's own
    }
    final line = Text.rich(TextSpan(children: text), maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false);
    if (tail.isEmpty) return line;
    final row = Row(mainAxisSize: MainAxisSize.min, children: tail);
    if (text.isEmpty) return ClipRect(child: _TextThenTail(gap: 0, children: [const SizedBox.shrink(), row]));
    return _TextThenTail(gap: size(root.layout?['spacing'] ?? 'small').clamp(FieldColors.of(buildContext).spacing.small,
        double.infinity), children: [line, row]);
  }

  /// Adds a child's inline spans (see [cellLine]).
  void _inline(FilledChild c, List<InlineSpan> out) {
    final colors = FieldColors.of(buildContext);
    if (c is FilledRun) {
      out.add(TextSpan(text: c.text));
      return;
    }
    final n = c as FilledNode;
    WidgetSpan block(Widget w) => WidgetSpan(alignment: PlaceholderAlignment.middle, child: w);
    switch (n.kind) {
      case 'run':
        out.addAll(_spansOf(n));
      case 'Separator' || 'Stretch':
        break;
      case 'Spacing':
        out.add(block(SizedBox(width: size(n.values['size']))));
      case 'Alert':
        final tone = DisplayTone.parse(n.stringValue('tone'));
        out.add(block(Icon(AlertWidget.iconOf(tone), color: colors.toneFill(tone), size: 18)));
        out.add(block(SizedBox(width: colors.spacing.extraSmall)));
        final content = _slot(n, 'AlertContent');
        if (content != null) _inline(content, out);
      case 'Group':
        final content = _slot(n, 'GroupContent');
        if (content != null) _inline(content, out);
      case 'row':
        final label = n.stringValue('label');
        if (label != null) out.add(TextSpan(text: '$label ', style: TextStyle(color: colors.secondaryText)));
        _inlineChildren(n, out);
      case 'EntityRenderer' || 'Box' || 'Each' || 'EachEmpty' || 'GroupContent' || 'GroupTitle' || 'AlertContent' ||
            'AlertTitle' || 'cell':
        _inlineChildren(n, out);
      default:
        out.add(block(node(n)));
    }
  }

  /// A container's children inline, its layout's gap between them (at least
  /// the small step, so parts of one line stay apart).
  void _inlineChildren(FilledNode n, List<InlineSpan> out) {
    final colors = FieldColors.of(buildContext);
    var gap = size(n.layout?['spacing'] ?? 'small');
    if (gap < colors.spacing.small) gap = colors.spacing.small;
    var first = true;
    for (final c in n.children) {
      if (c is FilledNode && (c.kind == 'Separator' || c.kind == 'Stretch')) continue;
      final before = out.length;
      if (!first) out.add(WidgetSpan(alignment: PlaceholderAlignment.middle, child: SizedBox(width: gap)));
      final mark = out.length;
      _inline(c, out);
      if (out.length == mark) {
        out.removeRange(before, out.length); // the child gave nothing: no gap either
      } else {
        first = false;
      }
    }
  }

  /// A container ([bounded]: its parent bounds its main direction, so runs
  /// may shrink and stretches take the free space).
  Widget container(FilledNode node, {required bool bounded}) {
    if (_marked(node)) return _outline(_plain.container(node, bounded: bounded));
    final layout = node.layout ?? const {'kind': 'HBoxLayout', 'spacing': 'small', 'alignment': 'center'};
    if (layout['kind'] == 'GridLayout') return _grid(node, layout, bounded: bounded);
    if (layout['kind'] == 'FormLayout' && !_cell) return _form(node, layout, bounded: bounded);
    // compact (phase 3-9): an HBoxLayout stacks, unless it keeps its children in one line
    final stacked = compact && layout['kind'] == 'HBoxLayout' && layout['keepInOneLine'] != true;
    final vertical = (layout['kind'] == 'VBoxLayout' || stacked) && !_cell;
    final gap = size(layout['spacing'] ?? 'small');
    final alignment = stacked ? 'start' : layout['alignment'] as String? ?? (vertical ? 'start' : 'center');
    final Widget body;
    if (vertical) {
      body = _flex(node.children, Axis.vertical, gap, alignment, bounded: false);
    } else if (layout['wrap'] == true && !_cell) {
      body = Wrap(
        spacing: gap,
        runSpacing: gap,
        crossAxisAlignment: switch (alignment) {
          'start' => WrapCrossAlignment.start,
          'end' => WrapCrossAlignment.end,
          _ => WrapCrossAlignment.center,
        },
        children: [
          for (final c in node.children)
            if (!(c is FilledNode && c.kind == 'Stretch')) child(c, bounded: false),
        ],
      );
    } else {
      body = _flex(node.children, Axis.horizontal, gap, alignment, bounded: bounded);
    }
    final margins = _cell ? 0.0 : size(layout['margins']);
    return margins == 0 ? body : Padding(padding: EdgeInsets.all(margins), child: body);
  }

  CrossAxisAlignment _cross(String alignment) => switch (alignment) {
        'start' => CrossAxisAlignment.start,
        'end' => CrossAxisAlignment.end,
        'stretch' => CrossAxisAlignment.stretch,
        'baseline' => CrossAxisAlignment.baseline,
        _ => CrossAxisAlignment.center,
      };

  /// A row or column of [children]: segments split by Stretch, spread to
  /// both ends when there is a Stretch and the direction is [bounded].
  Widget _flex(List<FilledChild> children, Axis axis, double gap, String alignment, {required bool bounded}) {
    final horizontal = axis == Axis.horizontal;
    var cross = _cross(alignment);
    if (!horizontal && cross == CrossAxisAlignment.baseline) cross = CrossAxisAlignment.start;
    // Stretch in a column on a page: the height is not bounded, nothing to share
    final segments = <List<FilledChild>>[[]];
    var stretches = 0;
    for (final c in children) {
      if (c is FilledNode && c.kind == 'Stretch') {
        stretches++;
        segments.add([]);
      } else {
        segments.last.add(c);
      }
    }
    final aligned = children.any((c) => c is FilledNode && c.hints?['alignment'] is String);
    Widget line(List<FilledChild> items, {required bool flexible}) {
      final widgets = <Widget>[];
      for (final c in items) {
        if (widgets.isNotEmpty) widgets.add(horizontal ? SizedBox(width: gap) : SizedBox(height: gap));
        widgets.add(_placed(c, axis, flexible: flexible));
      }
      return Flex(
        direction: axis,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: cross,
        textBaseline: cross == CrossAxisAlignment.baseline ? TextBaseline.alphabetic : null,
        children: widgets,
      );
    }

    Widget result;
    if (stretches == 0 || !bounded) {
      result = line([for (final s in segments) ...s], flexible: bounded && horizontal);
    } else {
      final firstWithText = segments.indexWhere((s) => s.isNotEmpty);
      result = Flex(
        direction: axis,
        mainAxisSize: MainAxisSize.max,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: cross == CrossAxisAlignment.baseline ? CrossAxisAlignment.center : cross,
        children: [
          for (var i = 0; i < segments.length; i++)
            if (segments[i].isEmpty)
              const SizedBox.shrink()
            else if (horizontal)
              Flexible(child: line(segments[i], flexible: true))
            else
              line(segments[i], flexible: false),
        ],
      );
      if (firstWithText < 0) result = const SizedBox.shrink();
    }
    if (aligned) result = horizontal ? IntrinsicHeight(child: result) : result;
    return result;
  }

  /// A child in a row or column: hint stretch → [Expanded], hint alignment
  /// → [Align]; runs and boxes shrink in a bounded row ([flexible]).
  Widget _placed(FilledChild c, Axis axis, {required bool flexible}) {
    final horizontal = axis == Axis.horizontal;
    var w = child(c, axis: axis, bounded: horizontal ? flexible : boundedWidth);
    if (c is FilledNode) {
      final align = c.hints?['alignment'];
      if (align is String) {
        if (align == 'stretch') {
          w = horizontal ? SizedBox(height: double.infinity, child: w) : SizedBox(width: double.infinity, child: w);
        } else {
          final v = switch (align) { 'start' => -1.0, 'end' => 1.0, _ => 0.0 };
          w = Align(alignment: horizontal ? Alignment(0, v) : AlignmentDirectional(v, 0), child: w);
        }
      }
      final stretch = c.hints?['stretch'];
      if (stretch is int && stretch > 0 && flexible) return Expanded(flex: stretch, child: w);
    }
    final shrinks = c is FilledRun || (c is FilledNode && _containerKinds.contains(c.kind));
    return shrinks && flexible ? Flexible(child: w) : w;
  }

  /// One child: a text run or a block, in a parent of direction [axis].
  Widget child(FilledChild c, {Axis axis = Axis.horizontal, bool bounded = true}) => switch (c) {
        FilledRun(:final text) => _text(text),
        FilledNode() => node(c, axis: axis, bounded: bounded),
      };

  Widget _text(String text, [TextStyle? style]) => _cell
      ? Text(text, style: style, overflow: TextOverflow.ellipsis, maxLines: 1, softWrap: false)
      : Text(text, style: style);

  FilledNode? _slot(FilledNode n, String kind) {
    for (final c in n.children) {
      if (c is FilledNode && c.kind == kind) return c;
    }
    return null;
  }

  /// A GridLayout (RN14.3, phase R2A): the `cell` nodes by their `row`,
  /// `column` and `span`; the columns share the width by `columnWeights`
  /// (equal without); a row's cells are top-aligned, a cell's hint
  /// `alignment` places its content across the cell. In a cell context, or
  /// where the width is not bounded, the cells stand on one line.
  Widget _grid(FilledNode node, Map<String, Object?> layout, {required bool bounded}) {
    final colors = FieldColors.of(buildContext);
    final columns = switch (layout['columns']) { final num n when n >= 1 => n.toInt(), _ => 1 };
    final rawWeights = layout['columnWeights'];
    final weights = rawWeights is List && rawWeights.length == columns && rawWeights.every((w) => w is num && w >= 1)
        ? [for (final w in rawWeights) (w as num).toInt()]
        : List.filled(columns, 1);
    final gap = size(layout['spacing']);
    final cells = [for (final c in node.children) if (c is FilledNode && c.kind == 'cell') c];
    if (compact && !_cell && bounded) {
      final narrow = switch (layout['columnsWhenCompact']) { final num n when n >= 1 => n.toInt(), _ => 1 };
      if (narrow < columns) return _compactGrid(cells, narrow, gap, layout);
    }
    if (_cell || !bounded) {
      // one line: the cells side by side, at least the small step apart
      return _flex(node.children, Axis.horizontal, gap < colors.spacing.small ? colors.spacing.small : gap, 'center',
          bounded: bounded);
    }
    int intOf(Object? v, int fallback) => v is num ? v.toInt() : fallback;
    final rows = <int, List<FilledNode>>{};
    for (final c in cells) {
      rows.putIfAbsent(intOf(c.values['row'], 0), () => []).add(c);
    }
    final rowWidgets = <Widget>[];
    for (final r in (rows.keys.toList()..sort())) {
      final items = <Widget>[];
      var at = 0;
      for (final c in rows[r]!..sort((a, b) => intOf(a.values['column'], 0).compareTo(intOf(b.values['column'], 0)))) {
        final column = intOf(c.values['column'], at).clamp(0, columns - 1);
        final span = intOf(c.values['span'], 1).clamp(1, columns - column);
        if (column > at) {
          items.add(Spacer(flex: weights.sublist(at, column).fold(0, (a, b) => a + b)));
        }
        if (items.isNotEmpty) items.add(SizedBox(width: gap));
        final align = c.stringValue('alignment');
        Widget content = _cellContent(c);
        if (align != 'stretch') {
          content = Align(
            alignment: switch (align) {
              'center' => AlignmentDirectional.topCenter,
              'end' => AlignmentDirectional.topEnd,
              _ => AlignmentDirectional.topStart,
            },
            child: content,
          );
        }
        items.add(Expanded(flex: weights.sublist(column, column + span).fold(0, (a, b) => a + b), child: content));
        at = column + span;
      }
      if (at < columns) items.add(Spacer(flex: weights.sublist(at).fold(0, (a, b) => a + b)));
      if (rowWidgets.isNotEmpty) rowWidgets.add(SizedBox(height: gap));
      rowWidgets.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: items));
    }
    final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: rowWidgets);
    final margins = size(layout['margins']);
    return margins == 0 ? body : Padding(padding: EdgeInsets.all(margins), child: body);
  }

  /// A GridLayout on a compact container (phase 3-9, P11 A): the cells in
  /// position order, flowing into [columns] equal columns (a span is cut to
  /// them; a cell that does not fit starts a row).
  Widget _compactGrid(List<FilledNode> cells, int columns, double gap, Map<String, Object?> layout) {
    int intOf(Object? v, int fallback) => v is num ? v.toInt() : fallback;
    final rowWidgets = <Widget>[];
    var items = <Widget>[];
    var at = 0;
    void close() {
      if (items.isEmpty) return;
      if (at < columns) items.add(Spacer(flex: columns - at));
      if (rowWidgets.isNotEmpty) rowWidgets.add(SizedBox(height: gap));
      rowWidgets.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: items));
      items = <Widget>[];
      at = 0;
    }

    final ordered = [...cells]..sort((a, b) {
        final r = intOf(a.values['row'], 0).compareTo(intOf(b.values['row'], 0));
        return r != 0 ? r : intOf(a.values['column'], 0).compareTo(intOf(b.values['column'], 0));
      });
    for (final c in ordered) {
      final span = intOf(c.values['span'], 1).clamp(1, columns);
      if (at + span > columns) close();
      if (items.isNotEmpty) items.add(SizedBox(width: gap));
      items.add(Expanded(flex: span, child: Align(alignment: AlignmentDirectional.topStart, child: _cellContent(c))));
      at += span;
    }
    close();
    final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: rowWidgets);
    final margins = size(layout['margins']);
    return margins == 0 ? body : Padding(padding: EdgeInsets.all(margins), child: body);
  }

  /// A read-only FormLayout on a page (RN14.3, phase R2B): its `row` nodes
  /// as a label column (the labels in the secondary text colour, as wide as
  /// the widest label, a medium step before the values) and the values; an
  /// empty row's value is "–" in the quiet colour, read as "empty"; a row
  /// with `spanBothColumns` takes the whole width and splits the label
  /// column (the labels line up within each run of labelled rows).
  Widget _form(FilledNode node, Map<String, Object?> layout, {required bool bounded}) {
    final colors = FieldColors.of(buildContext);
    final gap = size(layout['spacing'] ?? 'small');
    final rows = [for (final c in node.children) if (c is FilledNode && c.kind == 'row') c];
    final parts = <Widget>[];
    var table = <TableRow>[];
    void closeTable() {
      if (table.isEmpty) return;
      parts.add(Table(
        columnWidths: {
          0: const IntrinsicColumnWidth(),
          1: bounded ? const FlexColumnWidth() : const IntrinsicColumnWidth(),
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: table,
      ));
      table = [];
    }

    for (final (i, row) in rows.indexed) {
      final last = i == rows.length - 1;
      final bottom = last ? 0.0 : gap;
      if (row.values['spanBothColumns'] == true) {
        closeTable();
        final only = row.children.length == 1 ? row.children.first : null;
        parts.add(Padding(
          padding: EdgeInsets.only(bottom: bottom),
          child: only is FilledNode && only.kind == 'Separator'
              ? _separator(only, Axis.vertical, wide: bounded)
              : container(row, bounded: bounded),
        ));
        continue;
      }
      final label = row.stringValue('label');
      if (compact) {
        // compact (phase 3-9, duck 13): the label above its value
        closeTable();
        final Widget v = row.values['empty'] == true
            ? Semantics(label: 'empty', excludeSemantics: true, child: Text('–', style: TextStyle(color: colors.quietText)))
            : container(row, bounded: bounded);
        parts.add(Padding(
          padding: EdgeInsets.only(bottom: bottom),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            if (label != null) Text(label, style: TextStyle(color: colors.secondaryText, fontSize: 12)),
            v,
          ]),
        ));
        continue;
      }
      final Widget value = row.values['empty'] == true
          ? Semantics(label: 'empty', excludeSemantics: true, child: Text('–', style: TextStyle(color: colors.quietText)))
          : container(row, bounded: bounded);
      table.add(TableRow(children: [
        Padding(
          padding: EdgeInsets.only(right: label == null ? 0 : colors.spacing.medium, bottom: bottom),
          child: label == null ? const SizedBox.shrink() : Text(label, style: TextStyle(color: colors.secondaryText)),
        ),
        Padding(padding: EdgeInsets.only(bottom: bottom), child: value),
      ]));
    }
    closeTable();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: parts);
  }

  /// An Icon (RN14.8, phase R2B): the Material icon of its name in its
  /// size; in the tone's fill colour with a tone, else the text colour; its
  /// alt text is the semantics label, without one it is decorative. A name
  /// this library does not know draws the `help` icon.
  Widget _icon(FilledNode n) {
    final colors = FieldColors.of(buildContext);
    final toneName = n.stringValue('tone');
    final alt = n.stringValue('alt');
    final icon = Icon(
      rendererIcons[n.stringValue('icon')] ?? Icons.help_outline,
      size: pictureSize(n.values['size']),
      color: toneName == null ? null : colors.toneFill(DisplayTone.parse(toneName)),
      semanticLabel: alt,
    );
    return alt == null ? ExcludeSemantics(child: icon) : icon;
  }

  /// An Image (RN14.6, phase R2B), see [RenderedImage].
  Widget _image(FilledNode n) => RenderedImage(
        url: n.stringValue('url'),
        size: pictureSize(n.values['size'], fallback: 40),
        shape: n.stringValue('shape') ?? 'square',
        fit: n.stringValue('fit') ?? 'contain',
        empty: n.values['empty'] == true,
        alt: n.stringValue('alt'),
      );

  /// A run with roles (RN14.7, P84 A, phase R2B): its spans on one baseline.
  Widget _run(FilledNode n) => _cell
      ? Text.rich(TextSpan(children: _spansOf(n)), overflow: TextOverflow.ellipsis, maxLines: 1, softWrap: false)
      : Text.rich(TextSpan(children: _spansOf(n)));

  /// A grid cell's parts: one Separator across the row, else the parts side by side.
  Widget _cellContent(FilledNode cell) {
    final only = cell.children.length == 1 ? cell.children.first : null;
    if (only is FilledNode && only.kind == 'Separator') return _separator(only, Axis.vertical, wide: true);
    return container(cell, bounded: true);
  }

  /// A Separator (RN14.5, phase R2A): a 1 px line in the card border
  /// colour, horizontal (across a column, the whole width where it is
  /// [wide]) or vertical (20 px high, the height of a body line, in a row);
  /// its `spacing` before and after. The server sends its `direction`;
  /// without one it follows the parent's [axis]. Never sent in a cell.
  Widget _separator(FilledNode n, Axis axis, {required bool wide}) {
    final colors = FieldColors.of(buildContext);
    final space = size(n.values['spacing']);
    final vertical = switch (n.stringValue('direction')) {
      'vertical' => true,
      'horizontal' => false,
      _ => axis == Axis.horizontal,
    };
    if (vertical) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: space),
        child: Container(width: 1, height: 20, color: colors.cardBorder),
      );
    }
    return Padding(
      padding: EdgeInsets.symmetric(vertical: space),
      child: Container(height: 1, width: wide ? double.infinity : 24, color: colors.cardBorder),
    );
  }

  /// A Group (RN14.1, RN14.4, phase R2A); melted (a cell): its content only.
  Widget _group(FilledNode n, {required Axis axis, required bool bounded}) {
    final content = _slot(n, 'GroupContent');
    if (_cell || n.values['melted'] == true) {
      return content == null ? const SizedBox.shrink() : container(content, bounded: bounded);
    }
    final colors = FieldColors.of(buildContext);
    final title = _slot(n, 'GroupTitle');
    final frame = n.stringValue('frame') ?? 'card';
    final toneName = n.stringValue('tone');
    final tone = DisplayTone.parse(toneName);
    return _GroupFrame(
      frame: frame,
      strip: frame == 'card' && toneName != null && tone != DisplayTone.neutral ? colors.toneFill(tone) : null,
      collapsible: n.stringValue('collapsible') ?? 'no',
      wide: axis == Axis.vertical && bounded,
      title: title == null
          ? null
          : DefaultTextStyle.merge(
              style: TextStyle(color: colors.strongText, fontWeight: FontWeight.bold, fontSize: colors.type.body),
              child: container(title, bounded: false),
            ),
      content: content == null ? null : container(content, bounded: axis == Axis.vertical && bounded),
    );
  }

  /// An Alert (RN14.1, RN14.4, phase R2A). Page: a box in the tone's fill
  /// with the tone's icon, the title (bold) and the content in the tone's
  /// "on" colour, as the form's Alert. Melted (a cell): the tone's icon in
  /// the tone's fill colour before the content, no box, no title.
  Widget _alert(FilledNode n, {required Axis axis, required bool bounded}) {
    final colors = FieldColors.of(buildContext);
    final tone = DisplayTone.parse(n.stringValue('tone'));
    final content = _slot(n, 'AlertContent');
    final icon = AlertWidget.iconOf(tone);
    if (_cell || n.values['melted'] == true) {
      final words = content == null ? const SizedBox.shrink() : container(content, bounded: bounded);
      return Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: colors.toneFill(tone), size: 18),
        SizedBox(width: colors.spacing.extraSmall),
        if (bounded) Flexible(child: words) else words,
      ]);
    }
    final on = colors.onTone(tone);
    final title = _slot(n, 'AlertTitle');
    final wide = axis == Axis.vertical && bounded;
    // on the tone's fill, roles keep the "on" colour (phase R2B)
    final inside = FilledPainter(buildContext, renderContext,
        boundedWidth: boundedWidth, onTone: true, highlight: highlight, compact: compact);
    final text = DefaultTextStyle.merge(
      style: TextStyle(color: on, fontSize: colors.type.body),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        if (title != null)
          DefaultTextStyle.merge(
              style: const TextStyle(fontWeight: FontWeight.bold), child: inside.container(title, bounded: false)),
        if (content != null) inside.container(content, bounded: wide),
      ]),
    );
    final box = Container(
      decoration: BoxDecoration(color: colors.toneFill(tone), borderRadius: BorderRadius.circular(colors.smallRadius)),
      padding: EdgeInsets.symmetric(horizontal: colors.spacing.medium, vertical: colors.spacing.small + 4),
      child: Row(
        mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: on, size: 20),
          SizedBox(width: colors.spacing.small + 4),
          if (bounded) Flexible(child: text) else text,
        ],
      ),
    );
    return wide ? SizedBox(width: double.infinity, child: box) : box;
  }

  /// One block node of a known kind.
  Widget node(FilledNode n, {Axis axis = Axis.horizontal, bool bounded = true}) {
    if (_marked(n)) return _outline(_plain.node(n, axis: axis, bounded: bounded));
    final tone = DisplayTone.parse(n.stringValue('tone'));
    final words = n.runText;
    return switch (n.kind) {
      'Separator' => _separator(n, axis, wide: axis == Axis.vertical && bounded),
      'run' => _run(n),
      'Icon' => _icon(n),
      'Image' => _image(n),
      'Group' => _group(n, axis: axis, bounded: bounded),
      'Alert' => _alert(n, axis: axis, bounded: bounded),
      'Badge' => ToneBadgeBox(tone: tone, child: _text(words, ToneBadgeBox.textStyle(buildContext, tone))),
      'Chip' => ToneChipBox(tone: tone, child: _text(words, ToneChipBox.textStyle(buildContext))),
      'StatusDot' => ToneDotRow(tone: tone, child: _text(words, ToneDotRow.textStyle(buildContext))),
      'Spacing' => axis == Axis.horizontal || _cell
          ? SizedBox(width: size(n.values['size']))
          : SizedBox(height: size(n.values['size'])),
      'Stretch' => const SizedBox.shrink(),
      'Each' when n.values['showAs'] == 'table' => _eachTable(n),
      // a cell: chips that do not fit are cut at the cell's end (decided while building 1b-4); runs still end in "…"
      'Each' when _cell && n.children.any((c) => c is FilledNode) => ClipRect(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            child: container(n, bounded: false),
          ),
        ),
      _ => container(n, bounded: bounded),
    };
  }
}

/// A Group's frame drawn around widgets of the caller (renderables.md
/// RN10; phase 3-6): a form's Group that holds fields. The same frame as a
/// rendered Group on a page: [frame] (card, line, none), the tone strip of
/// a card ([tone], a [DisplayTone] name), the fold ([collapsible]: no,
/// open, closed), the [title] in the strong title style and the [content];
/// full width.
class RenderedGroupFrame extends StatelessWidget {
  /// Draws a Group's frame around [title] and [content].
  const RenderedGroupFrame(
      {super.key, this.frame = 'card', this.tone, this.collapsible = 'no', this.title, this.content});

  /// The frame: `card`, `line` or `none`.
  final String frame;

  /// The tone's name (`WARNING`); null or neutral: no strip.
  final String? tone;

  /// The fold: `no`, `open` or `closed`.
  final String collapsible;

  /// The title, drawn bold; null: none.
  final Widget? title;

  /// The content; null: none.
  final Widget? content;

  @override
  Widget build(BuildContext context) {
    final colors = FieldColors.of(context);
    final parsed = DisplayTone.parse(tone);
    return _GroupFrame(
      frame: frame,
      strip: frame == 'card' && tone != null && parsed != DisplayTone.neutral ? colors.toneFill(parsed) : null,
      collapsible: collapsible,
      wide: true,
      title: title == null
          ? null
          : DefaultTextStyle.merge(
              style: TextStyle(color: colors.strongText, fontWeight: FontWeight.bold, fontSize: colors.type.body),
              child: title!,
            ),
      content: content,
    );
  }
}

/// The frame of a Group on a page (phase R2A): card, line or none, the
/// title, the fold arrow when collapsible (open or closed; the open state
/// is not remembered, RN2.8) and the content.
class _GroupFrame extends StatefulWidget {
  const _GroupFrame({
    required this.frame,
    required this.strip,
    required this.collapsible,
    required this.wide,
    required this.title,
    required this.content,
  });

  final String frame;
  final Color? strip;
  final String collapsible;
  final bool wide;
  final Widget? title;
  final Widget? content;

  @override
  State<_GroupFrame> createState() => _GroupFrameState();
}

class _GroupFrameState extends State<_GroupFrame> {
  late bool _open = widget.collapsible != 'closed';

  @override
  Widget build(BuildContext context) {
    final colors = FieldColors.of(context);
    final folds = widget.collapsible == 'open' || widget.collapsible == 'closed';
    Widget? title = widget.title;
    if (title != null && folds) {
      title = InkWell(
        onTap: () => setState(() => _open = !_open),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(_open ? Icons.expand_more : Icons.chevron_right, size: 20, color: colors.secondaryText),
          SizedBox(width: colors.spacing.extraSmall),
          Flexible(child: title),
        ]),
      );
    }
    final showContent = widget.content != null && (!folds || _open);
    final body = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (title != null) title,
      if (title != null && widget.frame == 'line')
        Padding(
          padding: EdgeInsets.only(top: colors.spacing.extraSmall),
          child: Container(height: 1, width: widget.wide ? double.infinity : 24, color: colors.cardBorder),
        ),
      if (title != null && showContent) SizedBox(height: colors.spacing.small),
      if (showContent) widget.content!,
    ]);
    final Widget framed = switch (widget.frame) {
      'card' => Container(
          decoration: BoxDecoration(
            color: colors.surface,
            // the tone strip is the card's top edge, 4 px in the tone's fill (square corners: tokens radius.control 0)
            border: Border(
              top: BorderSide(color: widget.strip ?? colors.cardBorder, width: widget.strip == null ? 1 : 4),
              left: BorderSide(color: colors.cardBorder),
              right: BorderSide(color: colors.cardBorder),
              bottom: BorderSide(color: colors.cardBorder),
            ),
          ),
          padding: EdgeInsets.all(colors.spacing.medium),
          child: body,
        ),
      'line' => Padding(padding: EdgeInsets.symmetric(vertical: colors.spacing.extraSmall), child: body),
      _ => body,
    };
    return widget.wide ? SizedBox(width: double.infinity, child: framed) : framed;
  }
}

/// An Image of a rendered tree (renderables.md RN14.6, P80 A; phase R2B):
/// [url] loaded with Flutter's web fallback strategy (an `<img>` element when
/// the host sends no CORS headers), a square of [size] px with its [shape]
/// (square, rounded: the small radius, circle) and [fit] (contain, cover).
/// [empty] (whenEmpty keepSpace): a neutral grey box of the same size. No
/// [url] (the server refused it) or a load error: the `broken_image`
/// placeholder in a light box. [alt] is the semantics label.
class RenderedImage extends StatelessWidget {
  /// An image of [size] px.
  const RenderedImage({
    super.key,
    required this.url,
    required this.size,
    this.shape = 'square',
    this.fit = 'contain',
    this.empty = false,
    this.alt,
  });

  /// The checked URL (https or a relative path), or null. A relative path
  /// names a file of the app's own server, the backend ([resolveImageUrl]).
  final String? url;

  /// The longer side in logical pixels.
  final double size;

  /// square, rounded or circle.
  final String shape;

  /// contain or cover.
  final String fit;

  /// keepSpace for an empty source: a grey box.
  final bool empty;

  /// The words for screen readers; empty or null: decorative.
  final String? alt;

  @override
  Widget build(BuildContext context) {
    final colors = FieldColors.of(context);
    Widget box(Widget? child, Color color) =>
        Container(width: size, height: size, color: color, alignment: Alignment.center, child: child);
    Widget placeholder() => box(
        Icon(Icons.broken_image_outlined, size: (size * 0.5).clamp(14, 48), color: colors.quietText),
        colors.tableStripe);
    final Widget picture;
    if (empty) {
      picture = box(null, colors.cardBorder);
    } else if (url == null) {
      picture = placeholder();
    } else {
      picture = Image.network(
        resolveImageUrl(url!),
        width: size,
        height: size,
        fit: fit == 'cover' ? BoxFit.cover : BoxFit.contain,
        webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
        errorBuilder: (context, error, stack) => placeholder(),
        excludeFromSemantics: true,
      );
    }
    final Widget shaped = switch (shape) {
      'circle' => ClipOval(child: picture),
      'rounded' => ClipRRect(borderRadius: BorderRadius.circular(colors.smallRadius * 2), child: picture),
      _ => picture,
    };
    final label = alt;
    return label == null || label.isEmpty
        ? ExcludeSemantics(child: shaped)
        : Semantics(image: true, label: label, child: shaped);
  }
}

/// The address an Image loads (renderables.md RN14.6; phase RIMG): an
/// `https:` URL as it is; a relative path (`/pictures/a.png`, `files/a.png`)
/// names a file of the app's own server, which is the backend, not the
/// server of the web app: it is resolved against [base] (default
/// [backendUrl]), so `/pictures/a.png` becomes
/// `http://localhost:8091/pictures/a.png` for the demo. The server's URL
/// check has already refused every other form.
String resolveImageUrl(String url, {String base = backendUrl}) {
  if (url.toLowerCase().startsWith('https:')) return url;
  return Uri.parse(base.endsWith('/') ? base : '$base/').resolve(url).toString();
}

/// A cell's line (fix 4a, phase R2B): the text first, as wide as it needs
/// up to the whole width (then cut with "…"), then the tail of blocks at
/// their own size after a [gap], cut at the edge when the width runs out.
class _TextThenTail extends MultiChildRenderObjectWidget {
  const _TextThenTail({required this.gap, required super.children});

  final double gap;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTextThenTail(gap);

  @override
  void updateRenderObject(BuildContext context, _RenderTextThenTail renderObject) => renderObject.gap = gap;
}

class _TailParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderTextThenTail extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _TailParentData>, RenderBoxContainerDefaultsMixin<RenderBox, _TailParentData> {
  _RenderTextThenTail(this._gap);

  double _gap;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  bool _clips = false;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _TailParentData) child.parentData = _TailParentData();
  }

  @override
  void performLayout() {
    final text = firstChild!;
    final tail = childAfter(text)!;
    text.layout(BoxConstraints(maxWidth: constraints.maxWidth, maxHeight: constraints.maxHeight), parentUsesSize: true);
    tail.layout(BoxConstraints(maxHeight: constraints.maxHeight), parentUsesSize: true);
    final gap = text.size.width == 0 ? 0.0 : _gap;
    final height = text.size.height > tail.size.height ? text.size.height : tail.size.height;
    final width = text.size.width + gap + tail.size.width;
    size = constraints.constrain(Size(width, height));
    _clips = width > size.width;
    (text.parentData! as _TailParentData).offset = Offset(0, (size.height - text.size.height) / 2);
    (tail.parentData! as _TailParentData).offset = Offset(text.size.width + gap, (size.height - tail.size.height) / 2);
  }

  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMaxIntrinsicWidth(double height) {
    final text = firstChild!;
    final tail = childAfter(text)!;
    return text.getMaxIntrinsicWidth(height) + _gap + tail.getMaxIntrinsicWidth(height);
  }

  @override
  double computeMinIntrinsicHeight(double width) => computeMaxIntrinsicHeight(width);

  @override
  double computeMaxIntrinsicHeight(double width) {
    final text = firstChild!;
    final tail = childAfter(text)!;
    final a = text.getMaxIntrinsicHeight(width);
    final b = tail.getMaxIntrinsicHeight(double.infinity);
    return a > b ? a : b;
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) => defaultComputeDistanceToHighestActualBaseline(baseline);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  final LayerHandle<ClipRectLayer> _clip = LayerHandle<ClipRectLayer>();

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_clips) {
      _clip.layer = null;
      defaultPaint(context, offset);
      return;
    }
    _clip.layer = context.pushClipRect(needsCompositing, offset, Offset.zero & size, defaultPaint, oldLayer: _clip.layer);
  }

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }
}
