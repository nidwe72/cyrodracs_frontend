import 'package:flutter/material.dart';

import '../../core/display.dart';
import '../../core/rendered.dart';
import '../../theme/field_colors.dart';
import '../display/alert_widget.dart';
import '../display/tone_marks.dart';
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
/// * Context [RenderContext.cell]: one line, every layout drawn as a row
///   (RN4); a run that is too long ends in "…" (the blocks keep their
///   size). Context [RenderContext.page]: layouts as configured, runs may
///   wrap.
///
/// No place uses it yet: places keep their templates until phase 1b-8.
class RenderedView extends StatelessWidget {
  /// Draws [value] in [context].
  const RenderedView(this.value, {super.key, this.context = RenderContext.cell});

  /// Draws the transport [json] (read by [RenderedValue.fromJson]) in [context].
  RenderedView.fromJson(Object? json, {Key? key, RenderContext context = RenderContext.cell})
      : this(RenderedValue.fromJson(json), key: key, context: context);

  /// The rendered value.
  final RenderedValue value;

  /// Where the value is drawn.
  final RenderContext context;

  @override
  Widget build(BuildContext context) {
    final tree = value.drawableTree;
    if (tree == null || this.context == RenderContext.plain) return RenderedText(value, context: this.context);
    return LayoutBuilder(
      builder: (context, constraints) =>
          FilledPainter(context, this.context, boundedWidth: constraints.hasBoundedWidth).root(tree),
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
  FilledPainter(this.buildContext, this.renderContext, {this.boundedWidth = true});

  /// The context of the widget that paints (theme, tokens).
  final BuildContext buildContext;

  /// Where the value is drawn.
  final RenderContext renderContext;

  /// Whether the width is bounded, so runs may shrink and wrap.
  final bool boundedWidth;

  bool get _cell => renderContext == RenderContext.cell;

  /// Blocks that hold runs and may shrink in a bounded row like a run.
  static const _containerKinds = {
    'Box', 'Each', 'EachEmpty', 'cell', 'Group', 'GroupTitle', 'GroupContent', 'Alert', 'AlertTitle', 'AlertContent', //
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

  /// The root: its layout (the default HBoxLayout when it sends none).
  Widget root(FilledNode node) => container(node, bounded: boundedWidth);

  /// A container ([bounded]: its parent bounds its main direction, so runs
  /// may shrink and stretches take the free space).
  Widget container(FilledNode node, {required bool bounded}) {
    final layout = node.layout ?? const {'kind': 'HBoxLayout', 'spacing': 'small', 'alignment': 'center'};
    if (layout['kind'] == 'GridLayout') return _grid(node, layout, bounded: bounded);
    final vertical = layout['kind'] == 'VBoxLayout' && !_cell;
    final gap = size(layout['spacing'] ?? 'small');
    final alignment = layout['alignment'] as String? ?? (vertical ? 'start' : 'center');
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
    final text = DefaultTextStyle.merge(
      style: TextStyle(color: on, fontSize: colors.type.body),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        if (title != null)
          DefaultTextStyle.merge(style: const TextStyle(fontWeight: FontWeight.bold), child: container(title, bounded: false)),
        if (content != null) container(content, bounded: wide),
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
    final tone = DisplayTone.parse(n.stringValue('tone'));
    final words = n.runText;
    return switch (n.kind) {
      'Separator' => _separator(n, axis, wide: axis == Axis.vertical && bounded),
      'Group' => _group(n, axis: axis, bounded: bounded),
      'Alert' => _alert(n, axis: axis, bounded: bounded),
      'Badge' => ToneBadgeBox(tone: tone, child: _text(words, ToneBadgeBox.textStyle(buildContext, tone))),
      'Chip' => ToneChipBox(tone: tone, child: _text(words, ToneChipBox.textStyle(buildContext))),
      'StatusDot' => ToneDotRow(tone: tone, child: _text(words, ToneDotRow.textStyle(buildContext))),
      'Spacing' => axis == Axis.horizontal || _cell
          ? SizedBox(width: size(n.values['size']))
          : SizedBox(height: size(n.values['size'])),
      'Stretch' => const SizedBox.shrink(),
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
