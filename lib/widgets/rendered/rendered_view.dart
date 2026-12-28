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
/// * Otherwise the root's children side by side (the root's default
///   HBoxLayout, RN1): text runs as [Text] in the ambient style, the display
///   leaves Badge, Chip and StatusDot in the looks of today's form display
///   elements (`lib/widgets/display/tone_marks.dart`), with the small
///   spacing step between children and centred on one line.
/// * Context [RenderContext.cell]: one line; a run that is too long ends in
///   "…" (the blocks keep their size). Context [RenderContext.page]: runs
///   may wrap.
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

  /// The root: its children side by side (the default HBoxLayout).
  Widget root(FilledNode node) => _row(node.children);

  Widget _row(List<FilledChild> children) {
    final spacing = FieldColors.of(buildContext).spacing.small;
    final widgets = <Widget>[];
    for (final c in children) {
      if (widgets.isNotEmpty) widgets.add(SizedBox(width: spacing));
      final w = child(c);
      widgets.add(c is FilledRun && boundedWidth ? Flexible(child: w) : w);
    }
    return Row(mainAxisSize: MainAxisSize.min, children: widgets);
  }

  /// One child: a text run or a block.
  Widget child(FilledChild c) => switch (c) {
        FilledRun(:final text) => _text(text),
        FilledNode() => node(c),
      };

  Widget _text(String text, [TextStyle? style]) => _cell
      ? Text(text, style: style, overflow: TextOverflow.ellipsis, maxLines: 1, softWrap: false)
      : Text(text, style: style);

  /// One block node of a known kind.
  Widget node(FilledNode n) {
    final tone = DisplayTone.parse(n.stringValue('tone'));
    final words = n.runText;
    return switch (n.kind) {
      'Badge' => ToneBadgeBox(tone: tone, child: _text(words, ToneBadgeBox.textStyle(buildContext, tone))),
      'Chip' => ToneChipBox(tone: tone, child: _text(words, ToneChipBox.textStyle(buildContext))),
      'StatusDot' => ToneDotRow(tone: tone, child: _text(words, ToneDotRow.textStyle(buildContext))),
      _ => root(n),
    };
  }
}
