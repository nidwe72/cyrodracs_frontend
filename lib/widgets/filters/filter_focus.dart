import 'dart:async';

import 'package:flutter/widgets.dart';

/// Focus nodes of a grid's filter text fields, held in the host state like
/// their [TextEditingController]s (gridElement.md G1.6.10).
///
/// The hosts remount their TrinaGrid on every fetch (see `_gridGeneration`
/// in `app_view.dart`), which builds new filter fields in the header. The
/// controllers keep the text; this keeps the keyboard focus and the cursor:
/// call [beforeRemount] where the grid's key changes. The field that has
/// the focus gives it up before the remount (so the old field closes its
/// text input connection) and gets it back after the new grid is built,
/// with the cursor where it was (on the web a field selects all its text
/// when it gets the focus, so the next key would replace the word).
class FilterFieldFocus {
  final Map<String, FocusNode> _nodes = {};

  /// The focus node of the filter field [key] (same key as its controller).
  FocusNode node(String key) => _nodes.putIfAbsent(key, FocusNode.new);

  /// Call in the same step that changes the grid's key. [controllers] are
  /// the filter fields' controllers, by the same keys as the nodes.
  void beforeRemount(Map<String, TextEditingController> controllers) {
    String? focusedKey;
    for (final e in _nodes.entries) {
      if (e.value.hasPrimaryFocus) {
        focusedKey = e.key;
        break;
      }
    }
    if (focusedKey == null) return;
    final node = _nodes[focusedKey]!;
    final controller = controllers[focusedKey];
    final selection = controller?.selection;
    node.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // The field is gone (other view, form closed) or the node was replaced.
      if (_nodes[focusedKey] != node || node.context == null) return;
      void restore() {
        if (!node.hasFocus || controller == null || selection == null) return;
        if (!selection.isValid) return;
        final length = controller.text.length;
        controller.selection = TextSelection(
          baseOffset: selection.baseOffset.clamp(0, length),
          extentOffset: selection.extentOffset.clamp(0, length),
        );
      }
      // Added after the field's own listener, so it runs after the field's
      // select-all on focus.
      node.addListener(restore);
      node.requestFocus();
      // TrinaGrid wraps the grid in a FocusScope whose onFocusChange
      // (`setKeepFocus`) moves the focus to the grid's own node when the
      // scope gains it; the header is inside that scope. Focus changes are
      // applied in microtasks, so after them ask once more: the scope then
      // has the focus already and leaves it with the field.
      Timer.run(() {
        if (_nodes[focusedKey] == node && node.context != null && !node.hasPrimaryFocus) {
          node.requestFocus();
        }
        // Then stop restoring, so a later click into the field is left alone.
        Timer.run(() => node.removeListener(restore));
      });
    });
  }

  /// Forgets all nodes (e.g. another view with other columns is shown).
  /// They are disposed after the next frame, when the old fields are gone.
  void clear() {
    final old = _nodes.values.toList();
    _nodes.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final n in old) {
        n.dispose();
      }
    });
  }

  void dispose() {
    for (final n in _nodes.values) {
      n.dispose();
    }
    _nodes.clear();
  }
}
