// The right-click menu of a piece (formDesigner.md DS4.14, DS4.17; D2-16,
// D2-24; phase D2b), one menu for the boxes of the canvas and the rows of
// the tree: Delete, Duplicate (Ctrl+D), Rename (F2), and for a Table or
// inline forms "Change to inline forms" / "Change to table"; an entry that
// cannot be used is greyed with its reason. D3b: "Move to tab ▸" opens a
// second menu at the same place with the pages.
// The browser's own context menu is switched off only while the pointer is
// over the tree or the canvas, so the app's fields keep copy and paste.

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../widgets/test_id.dart';

/// One entry: [id] (`delete`, `duplicate`, `rename`, `changeToInlineForms`,
/// `changeToTable`; test id `designer.menu.<id>`), its words, its key, and
/// either [action] or the reason it is [greyed].
class PieceMenuEntry {
  const PieceMenuEntry({required this.id, required this.label, this.shortcut, this.action, this.greyed});

  final String id;
  final String label;
  final String? shortcut;
  final VoidCallback? action;
  final String? greyed;

  bool get enabled => action != null && greyed == null;
}

/// Shows the menu at [position] (global) and runs the chosen entry.
Future<void> showPieceMenu(BuildContext context, Offset position, List<PieceMenuEntry> entries) async {
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  final picked = await showMenu<PieceMenuEntry>(
    context: context,
    position: RelativeRect.fromRect(position & const Size(1, 1), Offset.zero & overlay.size),
    items: [
      for (final e in entries)
        PopupMenuItem<PieceMenuEntry>(
          value: e,
          enabled: e.enabled,
          child: testId(
            'designer.menu.${e.id}',
            SizedBox(
              width: 280,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  Expanded(child: Text(e.label)),
                  if (e.shortcut != null) Text(e.shortcut!, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                ]),
                if (e.greyed != null && e.greyed!.isNotEmpty)
                  testId('designer.menu.${e.id}.reason',
                      Text(e.greyed!, style: TextStyle(fontSize: 11, color: Colors.grey.shade600))),
              ]),
            ),
          ),
        ),
    ],
  );
  picked?.action?.call();
}

/// Switches the browser's context menu off while the pointer is over
/// [child] (the tree, the canvas) and back on when it leaves.
class NoBrowserMenu extends StatelessWidget {
  const NoBrowserMenu({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) return child;
    return MouseRegion(
      onEnter: (_) => BrowserContextMenu.disableContextMenu(),
      onExit: (_) => BrowserContextMenu.enableContextMenu(),
      child: child,
    );
  }
}
