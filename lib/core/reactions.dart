// Configured reactions (widgetLibrary.md WG11.4): the configuration names
// what happens when an event reaches the form. `reloadOnChangeOf` is the
// first one: element Y declares the elements X whose change reloads it.
//
// It listens on the form controller's node, so a [ValueChanged] of any of
// the form's elements reaches it on its way up the tree (element → form
// controller → editor frame → app, WG11.2). For a change of X it reloads
// every element that names X: a writable one is emptied (touched, so it is
// saved empty too) and gets the command "reload" on its element node (the
// screen drops what it shows of the old value); a read-only one (a dotted
// relay) keeps its value until the evaluation answers with the new one,
// emptied it would show nothing in between (`expressions.md` E3.5, LB2).
// Then the form is evaluated once with X as the changed element.
//
// Since phase 3-6 (renderables.md RN3.4) renderer pieces in a form name
// fields too ([PieceDescription.reloadOnChangeOf]: a container's stored
// entries, a display piece's automatic ones): a change of such a field
// evaluates the form, and the server answers the piece anew (it is never
// emptied).
//
// A listener further in (on the element) that handles the event
// ([CyEvent.stop]) stops the reaction too: configured reactions are not
// among the framework's own steps (WG11.3).

import 'description.dart';
import 'events.dart';
import 'form_controller.dart';

/// The `reloadOnChangeOf` reaction of one form (see the file comment).
class ReloadOnChangeOf {
  ReloadOnChangeOf._(this._form, this._dependents, this._evaluate);

  final FormController _form;

  /// Changed element key → the elements that reload on its change, in
  /// form order.
  final Map<String, List<ElementDescription>> _dependents;
  final void Function(String changedElement) _evaluate;

  /// Attaches the reaction the [elements] configure to [form];
  /// [evaluate] runs the form's evaluation after a change of the given
  /// element. Cancel the returned subscription when the form goes.
  /// [pieces] are the form's renderer pieces at any depth (phase 3-6): a
  /// change of a field one of them names evaluates the form.
  static Subscription attach(FormController form, List<ElementDescription> elements,
      {required void Function(String changedElement) evaluate, List<PieceDescription> pieces = const []}) {
    final dependents = <String, List<ElementDescription>>{};
    for (final e in elements) {
      for (final source in e.reloadOnChangeOf) {
        final list = dependents[source] ??= [];
        if (!list.contains(e)) list.add(e);
      }
    }
    for (final p in pieces) {
      for (final source in p.reloadOnChangeOf) {
        dependents[source] ??= [];
      }
    }
    final reaction = ReloadOnChangeOf._(form, dependents, evaluate);
    return form.on<ValueChanged>(reaction._onValueChanged);
  }

  void _onValueChanged(ValueChanged event) {
    final dependents = _dependents[event.key];
    if (dependents == null) return;
    for (final e in dependents) {
      if (!e.isWritable) continue;
      // emptied on screen, so touched: saved empty too
      _form.record.setValue(e.key, null);
      _form.element(e.key).command('reload');
    }
    _evaluate(event.key);
  }
}
