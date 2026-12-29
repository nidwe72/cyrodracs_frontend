import 'package:flutter/material.dart';

import '../../core/rendered.dart';

/// Draws one rendered value from the server's render service
/// (renderables.md RN1.1, RN8; phase 1a-4): the transport JSON
/// (`{"plain": …}` plus `"filled"` when the tree is more than text) in a
/// [RenderContext].
///
/// In step 1a every tree is one text run, so this draws exactly the text
/// that today's template text draws in the same place: a [Text] in the
/// ambient text style (no style of its own), in context [RenderContext.cell]
/// on one line with "…" like today's grid cells, in context
/// [RenderContext.plain] as the text is. A tree with a kind this library
/// does not know (a newer server) and a missing or unreadable tree draw the
/// plain string, and so does a tree with blocks (draw that with
/// `RenderedView`). Since phase 1b-8 the places send the plain string of a
/// text-only tree as the cell's text (R16 B), so the cells draw it as before.
class RenderedText extends StatelessWidget {
  /// Draws [value] in [context].
  const RenderedText(this.value, {super.key, this.context = RenderContext.cell});

  /// Draws the transport [json] (read by [RenderedValue.fromJson]) in [context].
  RenderedText.fromJson(Object? json, {Key? key, RenderContext context = RenderContext.cell})
      : this(RenderedValue.fromJson(json), key: key, context: context);

  /// The rendered value.
  final RenderedValue value;

  /// Where the value is drawn.
  final RenderContext context;

  @override
  Widget build(BuildContext context) {
    final text = value.text;
    return switch (this.context) {
      // As the grid cells draw a text today (defaultCellRenderer)
      RenderContext.cell => Text(text, overflow: TextOverflow.ellipsis, maxLines: 1),
      RenderContext.plain || RenderContext.page => Text(text),
    };
  }
}
