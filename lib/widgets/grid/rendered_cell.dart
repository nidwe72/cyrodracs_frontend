import 'package:flutter/material.dart';

import '../../core/rendered.dart';
import '../rendered/rendered_view.dart';

/// The key of a list row (GraphQL `viewData` and `gridData` items) that
/// holds the filled trees of its renderer cells by column key
/// (renderables.md RN7.1, RN8; phase 1b-8; the server's
/// `RendererLabels.FILLED_KEY`). Only cells whose tree is more than text are
/// in it; the cell itself keeps the plain string under its column key.
const String filledCellsKey = '@filled';

/// The rendered value of the cell [columnKey] of the row [entity] when the
/// server sent a tree for it (a renderer column whose tree is more than
/// text), else null: draw the cell's text as before.
RenderedValue? renderedCellValue(Map<String, dynamic>? entity, String columnKey) {
  final trees = entity?[filledCellsKey];
  if (trees is! Map) return null;
  final tree = trees[columnKey];
  if (tree is! Map) return null;
  final plain = entity?[columnKey];
  return RenderedValue.fromJson({'plain': plain is String ? plain : '', 'filled': tree});
}

/// A data cell that draws a renderer's tree (renderables.md RN7.1, RN8;
/// phase 1b-8): [RenderedView] in context cell (one line), the tooltip and
/// the screen-reader label are the plain string (RN7.2: the plain string is
/// also a cell's screen-reader label), so a test reads the same text as the
/// lists showed before the switch.
class RenderedCell extends StatelessWidget {
  /// Draws [value] in a list or table cell.
  const RenderedCell(this.value, {super.key});

  /// The cell's rendered value (plain string and tree).
  final RenderedValue value;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: value.plain,
      waitDuration: const Duration(milliseconds: 600),
      child: Semantics(
        label: value.plain,
        excludeSemantics: true,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: RenderedView(value, context: RenderContext.cell),
        ),
      ),
    );
  }
}
