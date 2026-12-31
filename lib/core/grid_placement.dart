// Where the cells of a GridLayout stand (renderables.md RN4, RN14.1;
// formDesigner.md DS4.6, phase D3b): the server's rule
// (`renderer/GridLayout.java`) in one function, used by the form view and by
// the designer's canvas, so both place the cells as the server's renderers
// do. The children fill the grid row by row, left to right, in order; a
// child's column span (1 by default) is capped at the columns; a child whose
// span does not fit into the rest of the row starts a new row.

/// One placed cell: the child at [index] stands in [row] from [column] over
/// [span] columns.
class GridCell {
  /// Creates a placed cell.
  const GridCell(this.index, this.row, this.column, this.span);

  /// The child's index among the grid's children.
  final int index;

  /// The row, from 0.
  final int row;

  /// The first column, from 0.
  final int column;

  /// The columns it takes.
  final int span;

  @override
  String toString() => 'GridCell($index: row $row, column $column, span $span)';
}

/// Places children with the column [spans] (one per child, in order) in a
/// grid of [columns] columns.
List<GridCell> placeGrid(List<int> spans, int columns) {
  final cols = columns < 1 ? 1 : columns;
  final out = <GridCell>[];
  var row = 0;
  var at = 0;
  for (var i = 0; i < spans.length; i++) {
    final span = spans[i].clamp(1, cols);
    if (at > 0 && at + span > cols) {
      row++;
      at = 0;
    }
    out.add(GridCell(i, row, at, span));
    at += span;
    if (at >= cols) {
      row++;
      at = 0;
    }
  }
  return out;
}

/// The cells of [placed] by row, in order.
List<List<GridCell>> gridRows(List<GridCell> placed) {
  final rows = <List<GridCell>>[];
  for (final c in placed) {
    while (rows.length <= c.row) {
      rows.add([]);
    }
    rows[c.row].add(c);
  }
  return rows;
}

/// The weights of [columns] columns: [weights] when there is one positive
/// weight per column, else equal (the server's `weightsOrEmpty`).
List<int> columnWeightsOf(List<int> weights, int columns) {
  final cols = columns < 1 ? 1 : columns;
  if (weights.length != cols || weights.any((w) => w < 1)) return List.filled(cols, 1);
  return weights;
}
