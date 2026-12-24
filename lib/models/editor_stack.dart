import '../models/data_form.dart';
import 'form_values.dart';

/// A pending child entity collected while the parent has no ID. The
/// server links it to the parent through the table it was added in
/// ([sourceElementCode]: the GRID's `parentReference`, `gridElement.md` G9).
class PendingChild {
  final String dataFormCode;
  final Map<String, dynamic> values;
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

  PendingChild({
    required this.dataFormCode,
    required this.values,
    required this.sourceElementCode,
    this.displayValues = const {},
    this.children = const [],
    this.sentKeys,
  });

  Map<String, dynamic> toJson() => {
    'dataFormCode': dataFormCode,
    'sourceElementCode': sourceElementCode,
    'values': sentKeys == null
        ? values
        : valuesToSend(values, isNew: true, sentKeys: sentKeys!),
    'pendingChildren': children.map((c) => c.toJson()).toList(),
  };
}

/// A single editor frame in the EditorStack.
class EditorFrame {
  final String dataFormCode;
  final int? entityId;
  final Map<String, dynamic> contextBindings;
  final String? breadcrumbLabel;
  final String? sourceElementCode;
  /// The table this frame was opened from, sent on save as `parent`
  /// (dataFormCode, elementCode, entityId of the parent); null for a
  /// frame opened from a list. The server sets the parent reference.
  final Map<String, dynamic>? parentLink;

  DataForm? form;
  Map<String, dynamic>? formState;
  Map<String, dynamic>? initialValues;
  /// The values the form started with (set once by the form, after
  /// defaults are filled in); "unsaved changes" compares against these.
  Map<String, dynamic>? baseline;
  /// The elements the user changed in this frame's form (FB2): a new
  /// record sends only these and its bindings. Kept here because the form
  /// is rebuilt when the user comes back from a row's form.
  final Set<String> touched = {};
  double scrollOffset = 0;
  final List<PendingChild> pendingChildren = [];

  EditorFrame({
    required this.dataFormCode,
    this.entityId,
    this.contextBindings = const {},
    this.breadcrumbLabel,
    this.sourceElementCode,
    this.parentLink,
    this.form,
    this.initialValues,
  });

  /// Changed values compared with [baseline], or pending children.
  bool get hasUnsavedChanges {
    if (pendingChildren.isNotEmpty) return true;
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
  void push(EditorFrame frame) {
    _frames.add(frame);
  }

  /// Pop the topmost frame. Returns the popped frame.
  EditorFrame? pop() {
    if (_frames.isEmpty) return null;
    return _frames.removeLast();
  }

  /// Pop all frames above the given index (inclusive of index+1 and above).
  /// Returns the list of popped frames.
  List<EditorFrame> popTo(int index) {
    final popped = <EditorFrame>[];
    while (_frames.length > index + 1) {
      popped.add(_frames.removeLast());
    }
    return popped;
  }

  /// Clear the entire stack.
  void clear() {
    _frames.clear();
  }

  /// Whether any frame in the stack has unsaved changes: values that
  /// differ from what the form started with, or collected pending children.
  bool get hasUnsavedChanges => _frames.any((f) => f.hasUnsavedChanges);

}
