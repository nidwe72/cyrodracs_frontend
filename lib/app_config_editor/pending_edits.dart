// One piece = one unit of work (formDesigner.md DS4.5; parley FD34 B,
// FD30 A; phase D1b): the property panel shown collects its changes and
// saves them together with Save. Leaving a piece with unsaved changes
// (another node, the mode switch, a structure step, undo, reload) asks
// Save / Discard / Stay, in the tree mode and in the designer mode.

import 'package:flutter/material.dart';

import '../widgets/test_id.dart';

/// The unsaved property changes of the panel shown. The panel attaches
/// itself while it is shown ([attach], [detach]) and calls [changed] when
/// its count of changes moves; the editor asks [mayLeave] before it leaves
/// the piece.
class PendingEdits extends ChangeNotifier {
  Object? _owner;
  String _piece = '';
  int Function() _count = _none;
  Future<bool> Function() _save = _saved;

  static int _none() => 0;
  static Future<bool> _saved() async => true;

  /// The panel [owner] shows piece [piece]: [count] says how many of its
  /// properties are changed and not saved, [save] saves them as one step
  /// (true when saved).
  void attach(Object owner, {required String piece, required int Function() count, required Future<bool> Function() save}) {
    _owner = owner;
    _piece = piece;
    _count = count;
    _save = save;
    WidgetsBinding.instance.addPostFrameCallback((_) => changed());
  }

  /// The panel [owner] is gone (a newer panel may have attached already).
  void detach(Object owner) {
    if (!identical(_owner, owner)) return;
    _owner = null;
    _piece = '';
    _count = _none;
    _save = _saved;
    // the panel goes while the tree is built: tell the listeners afterwards
    WidgetsBinding.instance.addPostFrameCallback((_) => changed());
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// The panel's changes moved (a field was edited).
  void changed() {
    if (!_disposed) notifyListeners();
  }

  /// The number of unsaved changes of the panel shown.
  int get count => _owner == null ? 0 : _count();

  bool get dirty => count > 0;

  /// The code of the piece the panel shows.
  String get piece => _piece;

  /// Saves the changes of the panel shown (true when saved or nothing to save).
  Future<bool> save() => _owner == null ? Future.value(true) : _save();

  /// True when the piece may be left: nothing unsaved, or the admin chose
  /// Save (and it was saved) or Discard in the modal dialog; false: Stay.
  Future<bool> mayLeave(BuildContext context) async {
    if (!dirty) return true;
    final n = count;
    final choice = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Unsaved changes'),
        content: Text('$_piece has $n ${n == 1 ? 'change' : 'changes'} that ${n == 1 ? 'is' : 'are'} not saved.'),
        actions: [
          testId('pendingEdits.stay', TextButton(onPressed: () => Navigator.pop(context, 'stay'), child: const Text('Stay'))),
          testId('pendingEdits.discard',
              TextButton(onPressed: () => Navigator.pop(context, 'discard'), child: const Text('Discard'))),
          testId('pendingEdits.save', FilledButton(onPressed: () => Navigator.pop(context, 'save'), child: const Text('Save'))),
        ],
      ),
    );
    switch (choice) {
      case 'save':
        return save();
      case 'discard':
        return true;
      default:
        return false;
    }
  }
}
