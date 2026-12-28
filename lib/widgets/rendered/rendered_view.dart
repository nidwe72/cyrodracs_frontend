import 'package:flutter/material.dart';

import '../../core/display.dart';
import '../../core/rendered.dart';
import '../../theme/field_colors.dart';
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
  static const _containerKinds = {'Box', 'Each', 'EachEmpty'};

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

  /// One block node of a known kind.
  Widget node(FilledNode n, {Axis axis = Axis.horizontal, bool bounded = true}) {
    final tone = DisplayTone.parse(n.stringValue('tone'));
    final words = n.runText;
    return switch (n.kind) {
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
