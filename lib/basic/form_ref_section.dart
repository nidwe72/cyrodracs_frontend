// One form inside another (renderables.md RN10, RN15.16 "3-10 built";
// parley P33 A, P44 A, P135 A with all its recommendations; phase 3-10).
//
// A FormRef's children are drawn as cards, each an inline copy of the
// embedded form (FormRendererView with `embedded: true`: no actions, no
// message, no title) on its own controller and data source. New, changed
// and removed children are held here, in a [FormRefModel] that the outer
// form's controller keeps ([FormController.embedded]), and the outer form
// sends them with its save as pending entries (`pendingChildren` with
// `entityId` / `remove` for stored children): the server saves the outer
// record and its children in one transaction, parent first.
//
// - "+ Add" appends an empty child (the defaults of a new record); at the
//   limit `max` it stays visible but off ("3 of at most 3"). `min` is
//   checked at Save like a mandatory field. With one child (`repeat: one`)
//   there is no counter; with min 1 the child is always there.
// - ✕ on a new child drops it; on a stored child it marks it (struck
//   through, "Undo"): it is deleted with the next Save.
// - An added child left untouched is dropped at Save without a message.
// - A child's message shows in place under its field (its own check) and
//   the card gets a red edge; the outer form names it under Save.
// - Test ids: `form.<form>.formRef.<ref>` (the section), `.add`,
//   `.message`, `.child.<n>` (a card, n from 0), `.child.<n>.remove`,
//   `.child.<n>.undo`; the fields of child n are `field.<form>.<ref>.<n>.<element>`
//   (the child's test scope `<form>.<ref>.<n>`, its form `form.<form>.<ref>.<n>`).

import 'package:flutter/material.dart';

import '../core/description.dart';
import '../core/form_controller.dart';
import '../core/form_data_source.dart';
import '../core/models/form_values.dart';
import '../theme/field_colors.dart';
import '../widgets/test_id.dart';
import 'entity_form_data_source.dart';
import 'form_renderer_view.dart';

/// What the outer form asks of a child's view: validate its fields (the
/// mandatory ones, value formats; messages shown) and run its check with
/// every message shown. Set by the child's [FormRendererView].
class EmbeddedFormHooks {
  /// Validates the child's fields; true when none has a message.
  bool Function()? validate;

  /// Runs the child's check call; its messages (empty: none), or null when the call failed.
  Future<Map<String, String>?> Function()? check;
}

/// One child of a FormRef: a stored record ([entityId]) or a new one.
class FormRefChild {
  /// Creates a child with its [controller] and the values it was loaded with.
  FormRefChild({required this.localId, required this.entityId, required this.controller, required this.initialValues});

  /// The child's key in this model (stable while it lives).
  final int localId;

  /// The stored record's id; null for a new child.
  final int? entityId;

  /// The child's own controller (values, touched set, check, evaluation).
  final FormController controller;

  /// The values the child was loaded with (a new child: the defaults).
  final Map<String, Object?> initialValues;

  /// A stored child marked for deletion with the next Save.
  bool removed = false;

  /// The child view's hooks.
  final EmbeddedFormHooks hooks = EmbeddedFormHooks();

  /// The child's message after a blocked Save (red edge).
  bool hasError = false;

  /// Whether this is a new child.
  bool get isNew => entityId == null;

  /// A new child the user typed in (an untouched one is dropped at Save).
  bool get touched => controller.record.touched.isNotEmpty;

  /// A stored child whose values changed.
  bool get changed => !isNew && controller.hasUnsavedChanges;

  /// Counted for min / max: a stored child not removed, a touched new child.
  bool get counts => isNew ? touched : !removed;

  /// Sent with the save: a touched new child, a changed or removed stored one.
  bool get sent => isNew ? touched : (removed || changed);
}

/// The children of one FormRef of a form (phase 3-10), kept by the outer
/// form's controller ([FormController.embedded]) so they outlive the form
/// widget.
class FormRefModel extends ChangeNotifier implements EmbeddedChildren {
  /// Creates the model of [ref] in form [formCode].
  FormRefModel({required this.ref, required this.formCode});

  /// The FormRef.
  FormRefDescription ref;

  /// The outer form's code.
  final String formCode;

  /// The children in order: the stored ones (by id), then the added ones.
  final List<FormRefChild> children = [];

  /// The outer record the children were loaded for; null: a new record.
  int? loadedFor;

  /// Whether the stored children were loaded.
  bool loaded = false;

  /// The message of the limits after a blocked Save, or null.
  String? limitMessage;

  int _nextId = 0;
  bool _disposed = false;

  /// How many children count for min / max.
  int get count => children.where((c) => c.counts).length;

  /// The children shown with "+ Add" off: at [FormRefDescription.maxOrNull].
  bool get atMax {
    final max = ref.maxOrNull;
    return max != null && children.where((c) => !c.removed).length >= max;
  }

  @override
  bool get hasChanges => children.any((c) => c.sent);

  /// The data source of a child: the embedded form, linked to the outer
  /// record [outerId] when it is saved (the check then sets the link).
  EntityFormDataSource _source(int? outerId) => EntityFormDataSource(
        description: () => ref.embedded!,
        parentLink: () => outerId == null
            ? null
            : {'dataFormCode': formCode, 'elementCode': ref.key, 'entityId': outerId},
      );

  FormRefChild _child(int? entityId, Map<String, Object?> values, int? outerId) {
    final controller = FormController(data: _source(outerId), entityId: entityId);
    controller.writableKeys = [for (final e in ref.embedded!.elements) if (e.isWritable) e.key];
    return FormRefChild(localId: _nextId++, entityId: entityId, controller: controller, initialValues: values);
  }

  /// Loads the stored children of record [outerId] through the outer
  /// form's data source [outer] (its rows, then each child's values); a new
  /// record has none. With one child and min 1 an empty child is added,
  /// except in the designer's [preview] (it shows what is stored).
  Future<void> load(FormDataSource outer, int? outerId, {bool preview = false}) async {
    if (loaded && loadedFor == outerId) return;
    loaded = true;
    loadedFor = outerId;
    final embedded = ref.embedded;
    if (embedded == null) return;
    if (outerId != null) {
      try {
        final page = await outer.rows(ref.key, entityId: outerId);
        for (final row in page.items) {
          final id = (row['id'] as num?)?.toInt();
          if (id == null) continue;
          final values = await _source(outerId).load(id) ?? const {};
          if (_disposed) return;
          children.add(_child(id, Map<String, Object?>.of(values), outerId));
        }
      } catch (_) {
        if (!preview) rethrow;
        // the Preview draws the title only when the children cannot be
        // fetched (not "No entries.": it does not know)
        loaded = false;
        if (!_disposed) notifyListeners();
        return;
      }
    }
    if (!preview && !ref.many && ref.min >= 1 && children.isEmpty) await add(outerId);
    if (!_disposed) notifyListeners();
  }

  /// Appends a new child with the defaults of a new record.
  Future<void> add(int? outerId) async {
    if (ref.embedded == null || atMax) return;
    Map<String, Object?> values = const {};
    try {
      values = await _source(outerId).load(null) ?? const {};
    } catch (_) {
      // without defaults the child starts empty
    }
    if (_disposed) return;
    children.add(_child(null, Map<String, Object?>.of(values), outerId));
    limitMessage = null;
    notifyListeners();
  }

  /// ✕: a new child is dropped, a stored one marked for deletion.
  void remove(FormRefChild child) {
    if (child.isNew) {
      children.remove(child);
      child.controller.dispose();
    } else {
      child.removed = true;
    }
    limitMessage = null;
    notifyListeners();
  }

  /// Takes back the removal of a stored child.
  void undo(FormRefChild child) {
    child.removed = false;
    notifyListeners();
  }

  /// The pending entries the outer save sends (the server's
  /// `PendingChildInput`): a touched new child with its touched values, a
  /// changed stored child with all its writable values, a removed stored
  /// child with `remove`.
  List<Map<String, dynamic>> entries() => [
        for (final c in children)
          if (c.sent)
            {
              'dataFormCode': ref.form,
              'sourceElementCode': ref.key,
              if (c.entityId != null) 'entityId': c.entityId,
              if (c.removed) 'remove': true,
              'values': c.removed
                  ? <String, dynamic>{}
                  : valuesToSend(c.controller.writableValues,
                      isNew: c.isNew, sentKeys: c.controller.record.touched),
              'pendingChildren': const <Map<String, dynamic>>[],
            },
      ];

  /// The limits' message for the current children, or null.
  String? limitProblem() {
    if (!ref.editable) return null;
    final n = count, max = ref.maxOrNull;
    final what = ref.childLabel;
    if (n < ref.min) return 'needs at least ${ref.min} ${ref.min == 1 ? 'entry' : 'entries'} ($what)';
    if (max != null && n > max) return 'allows at most $max ${max == 1 ? 'entry' : 'entries'} ($what)';
    return null;
  }

  /// Validates every child that is sent (its fields' messages show) and
  /// the limits; false when something blocks the Save.
  bool validate() {
    var ok = true;
    for (final c in children) {
      c.hasError = false;
      if (!c.sent || c.removed) continue;
      final valid = c.hooks.validate?.call() ?? true;
      if (!valid) {
        c.hasError = true;
        ok = false;
      }
    }
    limitMessage = limitProblem();
    if (limitMessage != null) ok = false;
    notifyListeners();
    return ok;
  }

  /// Runs the check of every child that is sent (its messages show in
  /// place); false when a child has a message.
  Future<bool> check() async {
    var ok = true;
    for (final c in children) {
      if (!c.sent || c.removed) continue;
      final messages = await c.hooks.check?.call();
      if (messages != null && messages.isNotEmpty) {
        c.hasError = true;
        ok = false;
      }
    }
    if (!_disposed) notifyListeners();
    return ok;
  }

  @override
  void dispose() {
    _disposed = true;
    for (final c in children) {
      c.controller.dispose();
    }
    super.dispose();
  }
}

/// The FormRef's place in the outer form: its title, the children's cards,
/// "+ Add" and the limits' message.
class FormRefSection extends StatefulWidget {
  /// Creates the section of [model] for the outer record [outerId].
  const FormRefSection({
    super.key,
    required this.model,
    required this.outer,
    required this.outerId,
    required this.scope,
    this.preview = false,
  });

  /// The FormRef's children.
  final FormRefModel model;

  /// The outer form's data source (its rows give the stored children).
  final FormDataSource outer;

  /// The outer record's id; null for a new record.
  final int? outerId;

  /// The outer form's test scope (its code).
  final String scope;

  /// In the designer's preview: read-only cards without ＋ and ✕; the
  /// children of a saved record are loaded, a new record loads nothing
  /// (FD88 A).
  final bool preview;

  @override
  State<FormRefSection> createState() => _FormRefSectionState();
}

class _FormRefSectionState extends State<FormRefSection> {
  FormRefModel get _model => widget.model;
  FormRefDescription get _ref => _model.ref;
  String get _id => 'form.${widget.scope}.formRef.${_ref.key}';

  @override
  void initState() {
    super.initState();
    _model.addListener(_changed);
    // the Preview of a saved record shows its stored children too (FD88 A)
    if (!widget.preview || widget.outerId != null) _model.load(widget.outer, widget.outerId, preview: widget.preview);
  }

  @override
  void didUpdateWidget(FormRefSection old) {
    super.didUpdateWidget(old);
    if (!identical(old.model, widget.model)) {
      old.model.removeListener(_changed);
      widget.model.addListener(_changed);
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _model.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final embedded = _ref.embedded;
    final children = _model.children;
    final editable = _ref.editable && !widget.preview;
    final max = _ref.maxOrNull;
    final shown = children.where((c) => !c.removed).length;
    final canRemove = editable && (_ref.many || _ref.min < 1);
    return testId(_id, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(_ref.title, style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.onSurface)),
      ),
      if (embedded == null)
        Text("The form '${_ref.form}' is not in the configuration.",
            style: TextStyle(color: theme.colorScheme.error))
      else if (children.isEmpty && _model.loaded)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text('No entries.', style: TextStyle(color: theme.hintColor)),
        ),
      for (var i = 0; i < children.length; i++) _card(context, i, children[i], embedded!, canRemove),
      if (editable && embedded != null && (_ref.many || shown == 0))
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, children: [
          testId('$_id.add', TextButton.icon(
            onPressed: _model.atMax ? null : () => _model.add(widget.outerId),
            icon: const Icon(Icons.add, size: 18),
            label: Text('Add ${_ref.childLabel}'),
          )),
          if (_ref.many && max != null)
            Text('$shown of at most $max', style: TextStyle(color: theme.hintColor, fontSize: 12)),
        ]),
      if (_model.limitMessage != null)
        testId('$_id.message', Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('${_ref.title}: ${_model.limitMessage}',
              style: TextStyle(color: theme.colorScheme.error, fontSize: 12)),
        )),
    ]));
  }

  Widget _card(BuildContext context, int index, FormRefChild child, FormDescription embedded, bool canRemove) {
    final theme = Theme.of(context);
    final colors = FieldColors.of(context);
    final childScope = '${widget.scope}.${_ref.key}.$index';
    final cardId = '$_id.child.$index';
    final title = _ref.many ? '${_ref.childLabel} ${index + 1}' : _ref.childLabel;
    final view = FormRendererView(
      key: ValueKey('formRef.${_ref.key}.${child.localId}'),
      form: embedded,
      entityId: child.entityId,
      initialValues: child.controller.formState ?? child.initialValues,
      controller: child.controller,
      embedded: true,
      embeddedHooks: child.hooks,
      testScope: childScope,
      readOnly: !_ref.editable || child.removed || widget.preview,
      preview: widget.preview,
      layout: FormLayout.panel,
    );
    final header = Row(children: [
      Expanded(
        child: Text(title,
            style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurface,
                decoration: child.removed ? TextDecoration.lineThrough : null)),
      ),
      if (child.isNew)
        Container(
          margin: const EdgeInsets.only(right: 4),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          decoration: BoxDecoration(color: colors.pendingBadge, borderRadius: BorderRadius.circular(4)),
          child: const Text('unsaved', style: TextStyle(fontSize: 11)),
        ),
      if (child.removed)
        testId('$cardId.undo', TextButton(onPressed: () => _model.undo(child), child: const Text('Undo')))
      else if (canRemove)
        testId('$cardId.remove', IconButton(
          tooltip: child.isNew ? 'Remove' : 'Remove (deleted with Save)',
          icon: const Icon(Icons.close, size: 18),
          onPressed: () => _model.remove(child),
        )),
    ]);
    return testId(cardId, Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(
        color: child.isNew ? colors.pendingRow : null,
        border: Border.all(
            color: child.hasError ? theme.colorScheme.error : theme.colorScheme.outlineVariant,
            width: child.hasError ? 2 : 1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        header,
        // `form.<form>.<ref>.<n>`: the child's form by its test scope (a
        // test finds it as a form of its own; its fields carry that scope)
        testId('form.$childScope', Opacity(opacity: child.removed ? 0.45 : 1,
            child: Padding(padding: const EdgeInsets.only(right: 8), child: view))),
      ]),
    ));
  }
}
