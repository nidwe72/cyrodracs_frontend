// A column that shares the height it is given (renderables.md RN4 "Sharing
// the height", parley P12 A, P134 A; phase 3-9): the layout of a form set to
// "fill window".

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Children one below the other, full width, that share the height the
/// column must at least take (its incoming minimum height): the children
/// without a [FillSlot] (or with flex 0) take their own height; what is left
/// goes to the [FillSlot] children by their flex, each at least its
/// [FillSlot.minHeight]. When the children need more than the minimum, the
/// column is as high as they need (its parent scrolls: no squeezing, and
/// never a second scroll inside).
///
/// A [FillSlot] that is [FillSlot.tight] (a table) gets exactly its share; one
/// that is not (a Tabs) gets its share as a minimum and may grow, so a column
/// inside it shares that minimum again.
class FillColumn extends MultiChildRenderObjectWidget {
  /// Creates a column of [children].
  const FillColumn({super.key, required super.children});

  @override
  RenderFillColumn createRenderObject(BuildContext context) => RenderFillColumn();
}

/// A child of a [FillColumn] that takes a share of the free height.
class FillSlot extends ParentDataWidget<FillParentData> {
  /// Places [child] with [flex] (0: its own height), at least [minHeight]
  /// high; [tight]: exactly its share, else its share as a minimum.
  const FillSlot({super.key, required this.flex, this.minHeight = 0, this.tight = true, required super.child});

  /// The child's share of the free height (its stretch factor).
  final int flex;

  /// The least height of the child when it shares (its minimum size).
  final double minHeight;

  /// Whether the child gets exactly its share (else at least its share).
  final bool tight;

  @override
  void applyParentData(RenderObject renderObject) {
    final data = renderObject.parentData! as FillParentData;
    if (data.flex == flex && data.minHeight == minHeight && data.tight == tight) return;
    data
      ..flex = flex
      ..minHeight = minHeight
      ..tight = tight;
    renderObject.parent?.markNeedsLayout();
  }

  @override
  Type get debugTypicalAncestorWidgetClass => FillColumn;
}

/// The parent data of a [FillColumn]'s children (see [FillSlot]).
class FillParentData extends ContainerBoxParentData<RenderBox> {
  /// The share of the free height; 0: the child's own height.
  int flex = 0;

  /// The least height when sharing.
  double minHeight = 0;

  /// Exactly the share (else at least).
  bool tight = true;
}

/// The render object of [FillColumn].
class RenderFillColumn extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, FillParentData>, RenderBoxContainerDefaultsMixin<RenderBox, FillParentData> {
  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! FillParentData) child.parentData = FillParentData();
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth.isFinite ? constraints.maxWidth : constraints.minWidth;
    final least = constraints.minHeight.isFinite ? constraints.minHeight : 0.0;
    final across = BoxConstraints.tightFor(width: width);
    var used = 0.0;
    var totalFlex = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final data = child.parentData! as FillParentData;
      if (data.flex <= 0) {
        child.layout(across, parentUsesSize: true);
        used += child.size.height;
      } else {
        totalFlex += data.flex;
      }
    }
    final free = math.max(0.0, least - used);
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final data = child.parentData! as FillParentData;
      if (data.flex <= 0) continue;
      final share = math.max(data.minHeight, free * data.flex / totalFlex);
      child.layout(
        BoxConstraints(
            minWidth: width, maxWidth: width, minHeight: share, maxHeight: data.tight ? share : double.infinity),
        parentUsesSize: true,
      );
    }
    var y = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      (child.parentData! as FillParentData).offset = Offset(0, y);
      y += child.size.height;
    }
    size = constraints.constrain(Size(width, math.max(least, y)));
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    var w = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      w = math.max(w, child.getMinIntrinsicWidth(height));
    }
    return w;
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    var w = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      w = math.max(w, child.getMaxIntrinsicWidth(height));
    }
    return w;
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
