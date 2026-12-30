import 'dart:collection';

import '../description.dart';
import '../events.dart';
import '../form_controller.dart';
import '../list_model.dart';
import '../record_model.dart';
import 'data_form.dart';
import 'form_values.dart';

/// A pending child entity collected while the parent has no ID. The
/// server links it to the parent through the table it was added in
/// ([sourceElementCode]: the GRID's `parentReference`, `gridElement.md` G9).
///
/// A record model (widgetLibrary.md WG4.4: pending rows are a list model
/// of record models), never edited again: it can only be removed.
class PendingChild extends RecordModel {
  /// The code of the form the row was filled in.
  final String dataFormCode;
  /// The code of the GRID element the row was added in.
  final String sourceElementCode;
  /// Display-friendly values for rendering in the GRID table (labels instead of IDs).
  final Map<String, dynamic> displayValues;
  /// Unsaved rows added in this row's own grids (bug-fix plan B6): they are
  /// saved with it, after it, with its new id as their bound value.
  final List<PendingChild> children;
  /// The keys of [values] the save sends (FB2, `dataForms.md` DF1.2: the
  /// fields the user changed and the bound ones); null = all. [values]
  /// keeps every field, for the row in the table.
  final Set<String>? sentKeys;

  /// Creates a pending row with its form, values and source table.
  PendingChild({
    required this.dataFormCode,
    required Map<String, dynamic> values,
    required this.sourceElementCode,
    this.displayValues = const {},
    this.children = const [],
    this.sentKeys,
  }) : super(values);

  /// The row's values (every field, for the row in the table).
  @override
  Map<String, dynamic> get values => valuesView;

  /// The row as the save sends it, with its own pending children.
  Map<String, dynamic> toJson() => {
    'dataFormCode': dataFormCode,
    'sourceElementCode': sourceElementCode,
    'values': sentKeys == null
        ? Map<String, dynamic>.of(values)
        : valuesToSend(values, isNew: true, sentKeys: sentKeys!),
    'pendingChildren': children.map((c) => c.toJson()).toList(),
  };
}

/// A single editor frame in the EditorStack.
class EditorFrame {
  /// The code of the form the frame edits.
  final String dataFormCode;
  /// The ID of the edited entity; null for a new one.
  final int? entityId;
  /// Values the frame's form takes from its context.
  final Map<String, dynamic> contextBindings;
  /// The label shown in the stack path, if set.
  final String? breadcrumbLabel;
  /// The code of the GRID element the frame was opened from, if any.
  final String? sourceElementCode;
  /// The table this frame was opened from, sent on save as `parent`
  /// (dataFormCode, elementCode, entityId of the parent); null for a
  /// frame opened from a list. The server sets the parent reference.
  final Map<String, dynamic>? parentLink;

  /// The frame's form as its description (widgetLibrary.md WG2): what
  /// the renderer draws; replaced on "Reload form".
  FormDescription? description;
  /// The values the form is filled with when it opens, if any.
  Map<String, dynamic>? initialValues;
  /// The scroll position of the frame's form.
  double scrollOffset = 0;

  /// The pending rows of this frame's tables (WG4.4), shared with its
  /// controller ([FormController.pending]).
  final ListModel<PendingChild> pendingRows = ListModel<PendingChild>();

  /// [pendingRows] as a list.
  late final List<PendingChild> pendingChildren = _PendingList(pendingRows);

  /// The frame's node in the event tree (widgetLibrary.md WG11.2): the
  /// parent of its controller; its own parent is the frame below it on
  /// the stack (a child row's frame hangs under its parent frame) or the
  /// stack's app node, set by [EditorStack.push].
  late final CoreNode node = CoreNode(name: 'frame $dataFormCode');

  FormController? _controller;

  /// The frame's form controller (widgetLibrary.md WG4.5): the frame owns
  /// it, so the form's state survives rebuilds of the form widget; the
  /// stack disposes it on every way out ([EditorStack.pop], [EditorStack.popTo],
  /// [EditorStack.clear]). Made with `pending: pendingRows`. Null for a
  /// frame without a form on screen.
  FormController? get controller => _controller;
  set controller(FormController? c) {
    assert(_controller == null, 'a frame owns one controller');
    assert(c == null || identical(c.pending, pendingRows), 'the controller holds the frame\'s pending rows');
    _controller = c;
    c?.parent = node;
  }

  Map<String, dynamic>? _formState;
  Map<String, dynamic>? _baseline;
  final Set<String> _touched = {};

  /// The form's writable values once the user changed one (else null);
  /// from the controller. The setter is for a frame without one.
  Map<String, dynamic>? get formState => _controller != null ? _controller!.formState : _formState;
  set formState(Map<String, dynamic>? v) => _formState = v;

  /// The values the form started with (set once by the form, after
  /// defaults are filled in); "unsaved changes" compares against these.
  /// From the controller; the setter is for a frame without one.
  Map<String, dynamic>? get baseline => _controller != null ? _controller!.baseline : _baseline;
  set baseline(Map<String, dynamic>? v) => _baseline = v;

  /// The elements the user changed in this frame's form (FB2): a new
  /// record sends only these and its bindings. Held by the controller's
  /// record model, so it outlives the form widget, which is rebuilt when
  /// the user comes back from a row's form.
  Set<String> get touched => _controller?.record.touched ?? _touched;

  /// Ends the frame's controller: answers that arrive later are dropped.
  void dispose() => _controller?.dispose();

  /// Creates a frame for the form [dataFormCode]; [description] or `form` gives its form.
  EditorFrame({
    required this.dataFormCode,
    this.entityId,
    this.contextBindings = const {},
    this.breadcrumbLabel,
    this.sourceElementCode,
    this.parentLink,
    FormDescription? description,
    // Today's model instead of [description], read as one
    DataForm? form,
    this.initialValues,
  }) : description = description ?? (form == null ? null : FormDescription.fromDataForm(form));

  /// Changed values compared with [baseline], or pending children.
  bool get hasUnsavedChanges {
    if (pendingChildren.isNotEmpty) return true;
    // the children of the form's FormRefs (phase 3-10)
    if (controller?.embedded.values.any((e) => e.hasChanges) ?? false) return true;
    final baseline = this.baseline, formState = this.formState;
    if (baseline == null || formState == null) return false;
    return !formValuesEqual(baseline, formState);
  }

  /// Whether this frame is editing an existing entity (has ID) vs creating new.
  bool get isNew => entityId == null;

  /// Label for the stack path tree.
  String get label {
    if (breadcrumbLabel != null) return breadcrumbLabel!;
    if (isNew) return 'New $dataFormCode';
    return '$dataFormCode #$entityId';
  }
}

/// Manages a stack of editor frames for nested entity editing.
class EditorStack {
  /// [app]: the root of the event tree (WG11.2) the frames hang under;
  /// the stack makes its own when none is given.
  EditorStack({CoreNode? app}) : app = app ?? CoreNode(name: 'app');

  /// The app's node: the parent of the first frame.
  final CoreNode app;

  final List<EditorFrame> _frames = [];

  /// The current stack depth (0 = no editor open).
  int get depth => _frames.length;

  /// Whether there are any frames on the stack.
  bool get isEmpty => _frames.isEmpty;

  /// Whether there are frames on the stack.
  bool get isNotEmpty => _frames.isNotEmpty;

  /// The topmost (active) frame, or null if stack is empty.
  EditorFrame? get current => _frames.isEmpty ? null : _frames.last;

  /// All frames (for stack path tree rendering).
  List<EditorFrame> get frames => List.unmodifiable(_frames);

  /// Push a new frame onto the stack.
  /// Its node hangs under the frame below it, or under [app].
  void push(EditorFrame frame) {
    frame.node.parent = _frames.isEmpty ? app : _frames.last.node;
    _frames.add(frame);
  }

  /// Pop the topmost frame and dispose it (WG4.5). Returns the popped
  /// frame; its values stay readable.
  EditorFrame? pop() {
    if (_frames.isEmpty) return null;
    return _frames.removeLast()..dispose();
  }

  /// Pop all frames above the given index (inclusive of index+1 and above),
  /// disposing them. Returns the list of popped frames.
  List<EditorFrame> popTo(int index) {
    final popped = <EditorFrame>[];
    while (_frames.length > index + 1) {
      popped.add(_frames.removeLast()..dispose());
    }
    return popped;
  }

  /// Clear the entire stack, disposing every frame (also when the screen
  /// holding the stack closes).
  void clear() {
    for (final f in _frames) {
      f.dispose();
    }
    _frames.clear();
  }

  /// Whether any frame in the stack has unsaved changes: values that
  /// differ from what the form started with, or collected pending children.
  bool get hasUnsavedChanges => _frames.any((f) => f.hasUnsavedChanges);

}

/// The frame's pending rows as a [List] over their list model, so a
/// change through either is seen by both.
class _PendingList extends ListBase<PendingChild> {
  _PendingList(this._model);
  final ListModel<PendingChild> _model;

  @override
  int get length => _model.length;

  @override
  set length(int n) {
    if (n > _model.length) throw UnsupportedError('pending rows: no empty rows');
    while (_model.length > n) {
      _model.removeAt(_model.length - 1);
    }
  }

  @override
  PendingChild operator [](int index) => _model[index];

  @override
  void operator []=(int index, PendingChild value) => _model.setItem(index, value);

  @override
  void add(PendingChild element) => _model.add(element);

  @override
  void addAll(Iterable<PendingChild> iterable) {
    for (final e in List.of(iterable)) {
      _model.add(e);
    }
  }

  @override
  bool remove(Object? element) {
    if (element is! PendingChild) return false;
    final i = _model.items.indexOf(element);
    if (i < 0) return false;
    _model.removeAt(i);
    return true;
  }

  @override
  PendingChild removeAt(int index) {
    final e = _model[index];
    _model.removeAt(index);
    return e;
  }
}
