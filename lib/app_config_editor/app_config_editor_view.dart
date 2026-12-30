import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/app_config_node.dart';
import '../widgets/test_id.dart';
import 'app_config_service.dart';
import 'app_config_tree_row.dart';
import 'app_config_detail_panel.dart';
import 'config_kinds.dart';
import 'config_node_data_source.dart';
import 'designer/designer_view.dart';
import 'editor_tree.dart';
import 'pending_edits.dart';
import 'tree_editor.dart';

/// What a step of the session changed, kept by the editor beside the
/// server's undo log (FD29 A): its renderer or form and its node, so the
/// first undo of a step elsewhere opens it before the second undoes it.
class _StepTarget {
  const _StepTarget({required this.ownerId, required this.ownerCode, required this.form, this.nodeId});

  final int ownerId;
  final String ownerCode;
  final bool form;
  final int? nodeId;
}

class _VisibleNode {
  final AppConfigNode node;
  final String key;
  final int depth;
  final String? parentKey;

  const _VisibleNode({
    required this.node,
    required this.key,
    required this.depth,
    this.parentKey,
  });
}

class AppConfigEditorView extends StatefulWidget {
  const AppConfigEditorView({super.key});

  @override
  State<AppConfigEditorView> createState() => _AppConfigEditorViewState();
}

class _AppConfigEditorViewState extends State<AppConfigEditorView> {
  final _service = AppConfigService();

  /// The coded forms' controllers, one per node id across tree reloads
  /// (`widgetLibrary.md` WG4.5).
  late final _configForms =
      ConfigFormControllers(root: () => _root, service: _service, onTreeChanged: _onTreeChanged);

  AppConfigNode? _root;
  String? _error;

  /// The kinds' descriptors (the insert list, the property panel); null
  /// while loading or when the server has none.
  ConfigKinds? _kinds;

  /// The tree shown: [_root] with the pieces of the renderers and tree forms.
  AppConfigNode? _shown;

  /// The session's copy time and undo/redo steps (the tool row's tooltips).
  ConfigSessionInfo _sessionInfo = const ConfigSessionInfo();

  /// A step was made on an older version (changed elsewhere): the editor
  /// is greyed until a reload (FD25 A).
  bool _conflict = false;

  final Set<String> _expandedKeys = {};
  String? _selectedKey;
  String _searchPattern = '';
  List<String> _matchKeys = [];
  int _matchIndex = -1;

  AppConfigNode? _detailNode;
  String? _detailKey;

  final FocusNode _focusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  /// Designer mode for forms (FD33 A, formDesigner.md DS3.7); a renderer
  /// or other configuration stays in tree mode while this is on.
  bool _designer = false;

  /// The unsaved property changes of the panel shown (FD34 B, FD30 A).
  final PendingEdits _pending = PendingEdits();

  /// The checker's warnings, for the canvas's ⚠ (designer mode).
  List<ConfigIssueInfo> _issues = const [];

  /// The steps of this session (newest last) and the undone ones (next
  /// last), beside the server's undo log (FD29 A).
  final List<_StepTarget> _done = [];
  final List<_StepTarget> _undone = [];

  // ---------------------------------------------------------------------------
  // Lifecycle
  // ---------------------------------------------------------------------------

  @override
  void initState() {
    super.initState();
    // one editor session per open editor (formDesigner.md DS5.8, phase 1b-6)
    _service.session = ConfigEditSession();
    _fetchTree();
    _fetchKinds();
  }

  @override
  void dispose() {
    _service.endSession();
    _pending.dispose();
    _configForms.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Data loading
  // ---------------------------------------------------------------------------

  /// The reload button: asks first when the shown piece has unsaved changes.
  Future<void> _reload() async {
    if (!await _pending.mayLeave(context)) return;
    await _fetchTree();
  }

  Future<void> _fetchTree() async {
    setState(() {
      _error = null;
      _root = null;
    });
    try {
      final root = await _service.fetchTree();
      setState(() {
        _root = root;
        _shown = root == null ? null : editorTree(root, _kinds);
        _conflict = false;
      });
      _focusNode.requestFocus();
      _refreshSession();
    } catch (e) {
      setState(() => _error = e.toString());
    }
  }

  void _onTreeChanged(AppConfigNode updatedTree) {
    setState(() {
      _root = updatedTree;
      _shown = editorTree(updatedTree, _kinds);
      _detailNode = null;
      _detailKey = null;
      _selectedKey = null;
    });
    _refreshSession();
  }

  Future<void> _fetchKinds() async {
    try {
      final json = await _service.fetchConfigKinds();
      if (!mounted) return;
      setState(() {
        _kinds = ConfigKinds.fromJson(json);
        if (_root != null) _shown = editorTree(_root!, _kinds);
      });
    } catch (_) {
      // without descriptors the tree shows the stored pieces only
    }
  }

  Future<void> _refreshSession() async {
    if (_designer) _refreshIssues();
    try {
      final info = await _service.fetchSession();
      if (mounted) setState(() => _sessionInfo = info);
    } catch (_) {
      // the tooltips stay as they were
    }
  }

  Future<void> _refreshIssues() async {
    try {
      final issues = await _service.fetchConfigIssues();
      if (mounted) setState(() => _issues = issues);
    } catch (_) {
      // the canvas then shows no ⚠
    }
  }

  // ---------------------------------------------------------------------------
  // Tree steps (renderables.md RN7.3; phase 1b-6): each is saved at once
  // as one step of the session's undo log.
  // ---------------------------------------------------------------------------

  /// The selected node's place, or null.
  TreePlace? get _place => _placeAt(_selectedKey);

  /// The place of the node at tree key [key], or null.
  TreePlace? _placeAt(String? key) {
    final kinds = _kinds;
    if (kinds == null || key == null || _shown == null) return null;
    final parts = key.split('-');
    final path = <AppConfigNode>[_shown!];
    for (final p in parts.skip(1)) {
      final i = int.tryParse(p);
      if (i == null || i >= path.last.children.length) return null;
      path.add(path.last.children[i]);
    }
    return TreePlace(path, kinds);
  }

  bool get _editable => !_conflict && _kinds != null;

  /// Runs a step (a unit of work of its own, FD34 B); asks first when the
  /// shown piece has unsaved changes (FD30 A). On success shows the new
  /// tree, selects node [selectId] (when given) or the node with the
  /// selected id, and notes the step's renderer or form (FD29 A) unless
  /// [record] is false (undo, redo, restore keep their own books). True
  /// when saved.
  Future<bool> _step(String name, Future<AppConfigNode?> Function() run,
      {int? Function()? selectId, bool record = true}) async {
    final keepId = _place?.node.id;
    final before = _place?.owner;
    if (!await _pending.mayLeave(context)) return false;
    if (!mounted) return false;
    _service.nextStep = name;
    try {
      final tree = await run();
      if (tree == null || !mounted) return false;
      final key = _selectedKey;
      setState(() {
        _root = tree;
        _shown = editorTree(tree, _kinds);
        _detailNode = null;
        _detailKey = null;
      });
      final id = selectId?.call() ?? keepId;
      if (id == null || !_select(id)) setState(() => _selectedKey = key);
      if (record) {
        final owner = _place?.owner ?? before;
        if (owner != null) {
          _done.add(_StepTarget(ownerId: owner.id, ownerCode: owner.code, form: owner.form, nodeId: id));
        } else {
          _done.clear(); // a step outside the trees: the books no longer match
        }
        _undone.clear();
      }
      _refreshSession();
      return true;
    } on ConfigChangeException catch (e) {
      if (!mounted) return false;
      if (e.conflict) setState(() => _conflict = true);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(e.message)));
      return false;
    } catch (e) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text('$e')));
      return false;
    } finally {
      // the canvas keeps its focus in designer mode (Esc ends its tool)
      if (mounted && _designerFormOf(_designer) == null) _focusNode.requestFocus();
    }
  }

  AppConfigNode? _designerFormOf(bool designer) => designer ? _designerForm : null;

  /// Selects node [id] after asking when the shown piece has unsaved
  /// changes (the canvas, the designer's banners).
  Future<void> _selectGuarded(int id) async {
    if (_place?.node.id == id) return;
    if (!await _pending.mayLeave(context)) return;
    if (mounted) _select(id);
  }

  /// Selects the node with row id [id] in the tree shown, opening its parents.
  bool _select(int id, {String? code}) {
    String? found;
    void walk(AppConfigNode n, String key) {
      if (found != null) return;
      if (n.id == id && (code == null || n.label == code) && n.isInstance) {
        found = key;
        return;
      }
      for (var i = 0; i < n.children.length; i++) {
        walk(n.children[i], '$key-$i');
      }
    }
    if (_shown == null) return false;
    walk(_shown!, 'root');
    final key = found;
    if (key == null) return false;
    setState(() {
      final parts = key.split('-');
      for (var i = 1; i < parts.length; i++) {
        _expandedKeys.add(parts.sublist(0, i).join('-'));
      }
      _selectedKey = key;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelected());
    return true;
  }

  bool _canMove(String direction) => _editable && (_place?.move(direction) != null);

  void _move(String direction) {
    final place = _place;
    final m = place?.move(direction);
    if (place == null || m == null) return;
    final id = place.node.id!;
    _step(m.step, () => _service.moveNode(id, parentId: m.parentId, position: m.position));
  }

  Set<String> _taken(TreePlace place) {
    final owner = place.owner;
    if (owner == null) return {};
    final ownerNode = place.path.lastWhere(
        (n) => n.id == owner.id && (n.isEntityRenderer || n.typeCode == 'DataForm'),
        orElse: () => place.path.first);
    return pieceCodes(ownerNode, place.kinds);
  }

  VoidCallback? get _insertAction {
    final place = _place;
    final target = place?.insertTarget;
    if (!_editable || place == null || target == null) return null;
    return () async {
      final groups = insertKinds(place.kinds, target.parentKind, form: place.owner!.form, holder: target.holder);
      if (groups.isEmpty) return;
      // the dialog asks for the chosen kind's required values (BUG-insert, phase 3-7)
      final picked = await showInsertDialog(context,
          groups: groups, taken: _taken(place), where: 'into ${target.holder?.label ?? place.node.label}', kinds: place.kinds);
      if (picked == null) return;
      final (kind, code, values) = picked;
      int? newId;
      await _step('insert ${kindLabel(kind)} $code', () async {
        final tree = await _service.insertNode(
            parentId: target.parentId,
            slot: target.slot,
            typeCode: kind,
            code: code,
            position: target.position,
            values: values);
        newId = _findId(tree, code, place.owner!.id);
        return tree;
      }, selectId: () => newId);
    };
  }

  /// The id of the node [code] in [owner]'s tree of the new [tree].
  int? _findId(AppConfigNode? tree, String code, int owner) {
    if (tree == null) return null;
    int? hit;
    void walk(AppConfigNode n, bool inside) {
      if (hit != null) return;
      final here = inside || n.id == owner;
      if (here && n.label == code && n.id != owner) hit = n.id;
      for (final c in n.children) {
        walk(c, here);
      }
    }
    walk(editorTree(tree, _kinds), false);
    return hit;
  }

  VoidCallback? get _deleteAction {
    final place = _place;
    if (!_editable || place == null || place.readOnly || place.owner == null) return null;
    final n = place.node;
    if (n.id == null || n.id == place.owner!.id || (n is EditorNode && n.isEmptySlot)) return null;
    if (n.typeCode == 'FormContent') return null;
    if (place.owner!.form && n.typeCode == 'DataFormElement') {
      return () => _deleteWithUses(n, place.owner!.id, place.container?.id);
    }
    return () async {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Delete ${n.label}?'),
          content: const Text('It goes with everything inside it; Undo brings it back.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            testIdButton('treeEditor.delete.ok', () => Navigator.pop(context, true), 'Delete'),
          ],
        ),
      );
      if (ok != true) return;
      final parent = place.container?.id;
      await _step('delete ${n.label}', () => _service.deleteNode(n.id!), selectId: () => parent);
    };
  }

  /// Deletes an Input or a Table of form [formId] after showing who uses
  /// it (formDesigner.md DS4.4; FD11 A): the reload entries removed
  /// together with it, and the warning about Java and tests.
  Future<void> _deleteWithUses(AppConfigNode n, int formId, int? selectAfter) async {
    if (!await _pending.mayLeave(context)) return;
    List<ConfigUseInfo> uses;
    try {
      uses = await _service.fetchConfigUses(n.label, formId: formId);
    } catch (_) {
      uses = const [];
    }
    if (!mounted) return;
    final cleaned = [for (final u in uses) if (u.cleanedUp) u];
    final others = [for (final u in uses) if (!u.cleanedUp) u];
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${n.label}?'),
        content: SizedBox(
          width: 420,
          child: testId(
            'designer.delete.uses',
            Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (cleaned.isEmpty)
                const Text('No other piece of the form reloads on it.')
              else ...[
                Text('Removed together with it (${cleaned.length}):'),
                const SizedBox(height: 4),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 180),
                  child: ListView(shrinkWrap: true, children: [
                    for (final u in cleaned)
                      Text('• reload entry of ${u.where}', style: const TextStyle(fontSize: 12)),
                  ]),
                ),
              ],
              for (final u in others) Text('• used by ${u.where}', style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 8),
              Text('Java code and UI tests may name ${n.label} too; the server cannot see them, so check them.',
                  style: TextStyle(fontSize: 12, color: Colors.orange.shade900)),
              const SizedBox(height: 4),
              const Text('Undo brings it back with the removed entries.', style: TextStyle(fontSize: 12)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          testIdButton('treeEditor.delete.ok', () => Navigator.pop(context, true), 'Delete'),
        ],
      ),
    );
    if (ok != true) return;
    await _step('delete ${n.label}', () => _service.deleteNode(n.id!), selectId: () => selectAfter);
  }

  VoidCallback? get _copyAction {
    final place = _place;
    if (!_editable || place == null || !place.isPiece || place.readOnly) return null;
    final n = place.node;
    return () async {
      final taken = _taken(place);
      final code = await showCodeDialog(context, title: 'Copy ${n.label}', initial: suggestCopy(n.label, taken), taken: taken);
      if (code == null) return;
      int? newId;
      await _step('copy ${n.label} as $code', () async {
        final tree = await _service.copyNode(n.id!, code);
        newId = _findId(tree, code, place.owner!.id);
        return tree;
      }, selectId: () => newId);
    };
  }

  VoidCallback? get _renameAction {
    final place = _place;
    if (!_editable || place == null || !place.isPiece || place.readOnly) return null;
    final n = place.node;
    return () async {
      final code = await showCodeDialog(context, title: 'Rename ${n.label}', initial: n.label, taken: _taken(place)..remove(n.label));
      if (code == null || code == n.label) return;
      await _step('rename ${n.label} to $code', () => _service.updateNode(n.id!, code: code));
    };
  }

  /// The step undo (or redo) takes next, when the editor's books match
  /// the server's log; null: not known (then it acts at once).
  _StepTarget? _nextTarget(bool undo) {
    final books = undo ? _done : _undone;
    final steps = undo ? _sessionInfo.undoSteps : _sessionInfo.redoSteps;
    return books.isNotEmpty && books.length == steps.length ? books.last : null;
  }

  /// The next step is on another renderer or form than the selection's.
  bool _elsewhere(_StepTarget? t) => t != null && t.ownerId != _place?.owner?.id;

  String? _historyTip(bool undo) {
    final steps = undo ? _sessionInfo.undoSteps : _sessionInfo.redoSteps;
    final t = _nextTarget(undo);
    if (steps.isEmpty || !_elsewhere(t)) return null;
    return '${undo ? 'Undo' : 'Redo'}: ${steps.first} · ${t!.ownerCode}';
  }

  /// Undo or redo (FD24 A, FD29 A): when the step is on another renderer
  /// or form, the first press opens it and selects its piece (a renderer:
  /// in tree mode), the second undoes it; nothing changes unseen.
  VoidCallback? _historyAction(bool undo) {
    final steps = undo ? _sessionInfo.undoSteps : _sessionInfo.redoSteps;
    if (_conflict || steps.isEmpty) return null;
    return () async {
      final t = _nextTarget(undo);
      if (_elsewhere(t)) {
        if (!await _pending.mayLeave(context)) return;
        if (!mounted) return;
        if (!(t!.nodeId != null && _select(t.nodeId!))) _select(t.ownerId);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
            content: testId('treeEditor.historyNote',
                Text('"${steps.first}" is on ${t.ownerCode}: press again to ${undo ? 'undo' : 'redo'} it.'))));
        _focusNode.requestFocus();
        return;
      }
      final ok = await _step(undo ? 'undo' : 'redo', undo ? _service.undo : _service.redo,
          selectId: () => t?.nodeId, record: false);
      if (!ok) return;
      if (t != null) {
        (undo ? _done : _undone).removeLast();
        (undo ? _undone : _done).add(t);
      } else {
        _done.clear();
        _undone.clear();
      }
    };
  }

  Future<void> _restoreAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restore all?'),
        content: Text('The whole configuration goes back to the session copy of ${_sessionInfo.copyTakenAt}; '
            'every step since is dropped.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          testIdButton('treeEditor.restore.ok', () => Navigator.pop(context, true), 'Restore all'),
        ],
      ),
    );
    if (ok == true && await _step('restore', _service.restoreSession, record: false)) {
      _done.clear();
      _undone.clear();
    }
  }

  /// "New form" (formDesigner.md DS4.8; FD16 B): the code and the entity,
  /// then an empty canvas; one step (the form, its entity, its content slot).
  Future<void> _newForm() async {
    if (!await _pending.mayLeave(context)) return;
    final forms = _root?.children.where((c) => c.isCollection && c.label == 'dataForms').firstOrNull;
    final parent = forms?.parentId ?? _root?.id;
    if (parent == null || !mounted) return;
    List<String> entities;
    try {
      entities = await _service.fetchEntityTypeNames();
    } catch (_) {
      entities = const [];
    }
    if (!mounted) return;
    final taken = {for (final f in forms?.children ?? const <AppConfigNode>[]) f.label};
    final picked = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _NewFormDialog(entities: entities, taken: taken),
    );
    if (picked == null) return;
    final (code, entity) = picked;
    int? newId;
    final ok = await _step('new form $code', () async {
      final tree = await _service.insertNode(
        parentId: parent,
        typeCode: 'DataForm',
        code: code,
        values: [ChildValueInput.enumValue('DataFormEntityType', entity, code: '${code}_entity')],
        children: [InsertChild(typeCode: 'FormContent', code: '${code}_content')],
      );
      final f = tree?.children.where((c) => c.isCollection && c.label == 'dataForms').firstOrNull;
      newId = f?.children.where((n) => n.label == code).firstOrNull?.id;
      return tree;
    }, selectId: () => newId);
    if (ok && mounted) {
      setState(() => _designer = true);
      _refreshIssues();
    }
  }

  /// The form the designer shows: the selection's form (not a flat one).
  AppConfigNode? get _designerForm {
    final owner = _place?.owner;
    if (owner == null || !owner.form || owner.readOnly) return null;
    final forms = _shown?.children.where((c) => c.isCollection && c.label == 'dataForms').firstOrNull;
    return forms?.children.where((f) => f.id == owner.id).firstOrNull;
  }

  /// The mode switch (FD33 A): asks first when the shown piece has unsaved
  /// changes; the tree and the selection stay.
  Future<void> _switchMode(bool designer) async {
    if (designer == _designer) return;
    final id = _place?.node.id;
    if (!await _pending.mayLeave(context)) return;
    if (!mounted) return;
    // a save in the dialog reloads the tree: the selection by its id
    if (id != null && _place?.node.id != id) _select(id);
    setState(() {
      _designer = designer;
      if (!designer) {
        // the tree mode shows the selected node's panel, as the designer did
        final key = _selectedKey;
        final place = _place;
        _detailKey = key;
        _detailNode = place?.node;
      }
    });
    if (designer) _refreshIssues();
  }

  /// Moves the dragged piece [id] onto the row at [key] (drag and drop in
  /// the tree, formDesigner.md DS2, DS4.2): into a node that holds pieces
  /// (at the end), else before the piece of that row.
  void _dropOnRow(int id, String key) {
    final target = _placeAt(key);
    String? from;
    void walk(AppConfigNode n, String k) {
      if (from != null) return;
      if (n.id == id && n.isInstance && (n is EditorNode || n.typeCode == 'DataFormElement')) {
        from = k;
        return;
      }
      for (var i = 0; i < n.children.length; i++) {
        walk(n.children[i], '$k-$i');
      }
    }
    if (_shown != null) walk(_shown!, 'root');
    final source = _placeAt(from);
    if (target == null || source == null || !source.isPiece || target.node.id == id) return;
    final code = source.node.label;
    if (target.holds(target.node)) {
      final parent = target.node.id!;
      _step('move $code into ${target.node.label}', () => _service.moveNode(id, parentId: parent, position: null));
      return;
    }
    final c = target.container;
    if (!target.isPiece || c == null || c.id == null) return;
    var position = target.index;
    if (identical(source.container, c) && source.index < position) position--;
    if (identical(source.container, c) && source.index == position) return;
    final parent = c.id!;
    _step('move $code', () => _service.moveNode(id, parentId: parent, position: position));
  }

  /// The editor's command keys, in the tree and on the canvas: Alt+arrows
  /// move (P130 A), Ctrl+Z / Ctrl+Shift+Z (Ctrl+Y) undo and redo, Del
  /// deletes (formDesigner.md DS4.14).
  KeyEventResult _commandKey(KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isAltPressed) {
      final direction = switch (event.logicalKey) {
        LogicalKeyboardKey.arrowUp => 'up',
        LogicalKeyboardKey.arrowDown => 'down',
        LogicalKeyboardKey.arrowRight => 'in',
        LogicalKeyboardKey.arrowLeft => 'out',
        _ => null,
      };
      if (direction != null) {
        if (_canMove(direction)) _move(direction);
        return KeyEventResult.handled;
      }
    }
    final ctrl = keyboard.isControlPressed || keyboard.isMetaPressed;
    if (ctrl && event.logicalKey == LogicalKeyboardKey.keyZ) {
      _historyAction(!keyboard.isShiftPressed)?.call();
      return KeyEventResult.handled;
    }
    if (ctrl && event.logicalKey == LogicalKeyboardKey.keyY) {
      _historyAction(false)?.call();
      return KeyEventResult.handled;
    }
    if (!ctrl && !keyboard.isAltPressed && event.logicalKey == LogicalKeyboardKey.delete) {
      _deleteAction?.call();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ---------------------------------------------------------------------------
  // Visible-node list
  // ---------------------------------------------------------------------------

  List<_VisibleNode> _buildVisible() {
    final result = <_VisibleNode>[];
    if (_shown != null) _collect(_shown!, 'root', 0, null, result);
    return result;
  }

  void _collect(AppConfigNode node, String key, int depth, String? parentKey,
      List<_VisibleNode> out) {
    out.add(_VisibleNode(node: node, key: key, depth: depth, parentKey: parentKey));
    if (_expandedKeys.contains(key)) {
      for (var i = 0; i < node.children.length; i++) {
        _collect(node.children[i], '$key-$i', depth + 1, key, out);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Search
  // ---------------------------------------------------------------------------

  void _updateSearch(String pattern) {
    final matches = pattern.isEmpty
        ? <String>[]
        : _buildVisible()
            .where((vn) =>
                vn.node.label.toLowerCase().contains(pattern.toLowerCase()))
            .map((vn) => vn.key)
            .toList();
    setState(() {
      _searchPattern = pattern;
      _matchKeys = matches;
      _matchIndex = matches.isNotEmpty ? 0 : -1;
      if (matches.isNotEmpty) _selectedKey = matches[0];
    });
    if (matches.isNotEmpty) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _scrollToSelected());
    }
  }

  void _clearSearch() {
    setState(() {
      _searchPattern = '';
      _matchKeys = [];
      _matchIndex = -1;
    });
    _focusNode.requestFocus();
  }

  void _navigateMatch(int delta) {
    if (_matchKeys.isEmpty) return;
    final newIndex =
        (_matchIndex + delta + _matchKeys.length) % _matchKeys.length;
    setState(() {
      _matchIndex = newIndex;
      _selectedKey = _matchKeys[newIndex];
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelected());
  }

  // ---------------------------------------------------------------------------
  // Selection & scroll
  // ---------------------------------------------------------------------------

  void _showDetail(String key, AppConfigNode node) =>
      setState(() {
        _detailKey = key;
        _detailNode = node;
      });

  /// Shows [node]'s panel; asks first when the panel shown has unsaved
  /// changes (FD30 A: the tree mode no longer drops them).
  Future<void> _showDetailGuarded(String key, AppConfigNode node) async {
    if (key != _detailKey && !await _pending.mayLeave(context)) return;
    if (mounted) _showDetail(key, node);
  }

  void _scrollToSelected() {
    if (!_scrollController.hasClients) return;
    final visible = _buildVisible();
    final idx = visible.indexWhere((n) => n.key == _selectedKey);
    if (idx < 0) return;
    const rowHeight = 32.0;
    final offset = (idx * rowHeight).clamp(
      _scrollController.position.minScrollExtent,
      _scrollController.position.maxScrollExtent,
    );
    _scrollController.animateTo(offset,
        duration: const Duration(milliseconds: 150), curve: Curves.easeOut);
  }

  // ---------------------------------------------------------------------------
  // Keyboard
  // ---------------------------------------------------------------------------

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (_commandKey(event) == KeyEventResult.handled) return KeyEventResult.handled;
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed) {
      return KeyEventResult.ignored;
    }

    if (event.logicalKey == LogicalKeyboardKey.escape) {
      if (_searchPattern.isNotEmpty) {
        _clearSearch();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      if (_searchPattern.isNotEmpty) {
        _updateSearch(_searchPattern.substring(0, _searchPattern.length - 1));
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      if (_searchPattern.isNotEmpty) {
        _navigateMatch(1);
      } else {
        final visible = _buildVisible();
        final idx = visible.indexWhere((n) => n.key == _selectedKey);
        if (idx == -1 && visible.isNotEmpty) {
          setState(() => _selectedKey = visible[0].key);
        } else if (idx + 1 < visible.length) {
          setState(() => _selectedKey = visible[idx + 1].key);
          WidgetsBinding.instance
              .addPostFrameCallback((_) => _scrollToSelected());
        }
      }
      return KeyEventResult.handled;
    }

    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      if (_searchPattern.isNotEmpty) {
        _navigateMatch(-1);
      } else {
        final visible = _buildVisible();
        final idx = visible.indexWhere((n) => n.key == _selectedKey);
        if (idx > 0) {
          setState(() => _selectedKey = visible[idx - 1].key);
          WidgetsBinding.instance
              .addPostFrameCallback((_) => _scrollToSelected());
        }
      }
      return KeyEventResult.handled;
    }

    if (_searchPattern.isEmpty) {
      if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
        final visible = _buildVisible();
        final idx = visible.indexWhere((n) => n.key == _selectedKey);
        if (idx >= 0 &&
            visible[idx].node.children.isNotEmpty &&
            !_expandedKeys.contains(visible[idx].key)) {
          setState(() => _expandedKeys.add(visible[idx].key));
        }
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
        final visible = _buildVisible();
        final idx = visible.indexWhere((n) => n.key == _selectedKey);
        if (idx >= 0) {
          final cur = visible[idx];
          if (_expandedKeys.contains(cur.key)) {
            setState(() => _expandedKeys.remove(cur.key));
          } else if (cur.parentKey != null) {
            setState(() => _selectedKey = cur.parentKey);
          }
        }
        return KeyEventResult.handled;
      }
    }

    if (event.logicalKey == LogicalKeyboardKey.enter) {
      final visible = _buildVisible();
      if (visible.isEmpty) return KeyEventResult.ignored;
      final vn = visible.firstWhere((n) => n.key == _selectedKey,
          orElse: () => visible.first);
      _showDetailGuarded(vn.key, vn.node);
      return KeyEventResult.handled;
    }

    final char = event.character;
    if (char != null && char.isNotEmpty && char.codeUnitAt(0) >= 32) {
      _updateSearch(_searchPattern + char);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Error: $_error',
                style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 12),
            ElevatedButton(
                onPressed: _fetchTree, child: const Text('Retry')),
          ],
        ),
      );
    }

    if (_root == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final visible = _buildVisible();
    final matchKeySet = _matchKeys.toSet();
    final designerForm = _designer ? _designerForm : null;

    final treePanel = Column(
      children: [
        _buildTreeHeader(),
        if (_conflict) _buildConflictBanner(),
        TreeToolRow(
          onInsert: _insertAction,
          canMove: _canMove,
          onMove: _move,
          onDelete: _deleteAction,
          onCopy: _copyAction,
          onRename: _renameAction,
          onUndo: _historyAction(true),
          onRedo: _historyAction(false),
          onRestore: _conflict || _sessionInfo.copyTakenAt == null ? null : _restoreAll,
          session: _sessionInfo,
          lastStep: _service.lastStep,
          undoTip: _historyTip(true),
          redoTip: _historyTip(false),
        ),
        if (_place?.converted ?? false) const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: ConvertedHint()),
        if (_searchPattern.isNotEmpty) _buildSearchBar(),
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            itemCount: visible.length,
            itemExtent: 32,
            itemBuilder: (context, i) => _treeRow(visible[i], matchKeySet, designerForm != null),
          ),
        ),
      ],
    );

    final Widget detailPanel;
    if (designerForm != null) {
      // designer mode: the selected node's panel at once (the canvas selects)
      final place = _place;
      detailPanel = _panelFor(_selectedKey, place?.node, stale: false, keySuffix: _root?.configVersion, reselect: true);
    } else {
      detailPanel = _panelFor(_detailKey, _detailNode, stale: _detailKey != _selectedKey);
    }
    final editorPanel = AbsorbPointer(
      absorbing: _conflict,
      child: Opacity(opacity: _conflict ? 0.5 : 1, child: detailPanel),
    );

    // Focus scoped to the tree panel only – so _onKey is never in the ancestor
    // chain when a TextField inside the detail panel has focus.
    final focusedTree = Focus(
      focusNode: _focusNode,
      onKeyEvent: _onKey,
      child: treePanel,
    );

    final Widget right = designerForm != null
        ? AbsorbPointer(
            absorbing: _conflict,
            child: Opacity(
              opacity: _conflict ? 0.5 : 1,
              child: FormDesignerView(
                key: ValueKey('designer.${designerForm.id}'),
                formNode: designerForm,
                root: _shown!,
                service: _service,
                kinds: _kinds,
                issues: _issues,
                selectedId: _place?.node.id,
                properties: detailPanel,
                onSelect: _selectGuarded,
                step: (name, run, {selectCode}) {
                  int? newId;
                  final owner = designerForm.id!;
                  return _step(name, () async {
                    final tree = await run();
                    if (selectCode != null) newId = _findId(tree, selectCode, owner);
                    return tree;
                  }, selectId: selectCode == null ? null : () => newId);
                },
                mayLeave: () => _pending.mayLeave(context),
                onOpenNode: (id) => _selectGuarded(id),
                onOpenMenu: _openMenu,
                onKey: _commandKey,
              ),
            ),
          )
        : editorPanel;

    final body = LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 600) {
          return Column(
            children: [
              Expanded(child: focusedTree),
              const Divider(height: 1, thickness: 1),
              Expanded(child: right),
            ],
          );
        }
        return Row(
          children: [
            SizedBox(width: designerForm != null ? 280 : 320, child: focusedTree),
            const VerticalDivider(width: 1, thickness: 1),
            Expanded(child: right),
          ],
        );
      },
    );
    return Column(children: [
      _buildModeBar(),
      const Divider(height: 1),
      Expanded(child: body),
    ]);
  }

  /// One row of the tree: tap selects (in designer mode after the leave
  /// question, the panel follows the selection), double tap opens the
  /// panel; a piece can be dragged onto another row (DS4.2).
  Widget _treeRow(_VisibleNode vn, Set<String> matchKeySet, bool designer) {
    Widget row = AppConfigTreeRow(
      node: vn.node,
      depth: vn.depth,
      isSelected: vn.key == _selectedKey,
      isExpanded: _expandedKeys.contains(vn.key),
      hasChildren: vn.node.children.isNotEmpty,
      isMatch: matchKeySet.contains(vn.key),
      onTap: () async {
        if (designer && vn.key != _selectedKey && !await _pending.mayLeave(context)) return;
        if (!mounted) return;
        setState(() => _selectedKey = vn.key);
        _focusNode.requestFocus();
      },
      onDoubleTap: () {
        setState(() => _selectedKey = vn.key);
        _showDetailGuarded(vn.key, vn.node);
        // Do not re-focus the tree – the detail panel needs focus next.
      },
      onToggle: () => setState(() {
        if (_expandedKeys.contains(vn.key)) {
          _expandedKeys.remove(vn.key);
        } else {
          _expandedKeys.add(vn.key);
        }
      }),
    );
    final kinds = _kinds;
    if (kinds == null || !_editable) return row;
    final piece = vn.node.id != null && vn.node.isInstance && kinds.isPiece(vn.node.typeCode) &&
        (vn.node is EditorNode || vn.node.typeCode == 'DataFormElement');
    if (piece) {
      row = Draggable<int>(
        data: vn.node.id,
        feedback: Material(
          elevation: 4,
          child: Container(padding: const EdgeInsets.all(6), color: Colors.blue.shade50, child: Text(vn.node.label)),
        ),
        child: row,
      );
    }
    return DragTarget<int>(
      onWillAcceptWithDetails: (d) => d.data != vn.node.id,
      onAcceptWithDetails: (d) => _dropOnRow(d.data, vn.key),
      builder: (context, candidates, _) => candidates.isEmpty
          ? row
          : Container(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.blue.shade600, width: 2))),
              child: row,
            ),
    );
  }

  /// The property panel of [node] at [key]: the descriptor panel of a
  /// piece, slot, layout or rule, else the hand-built panel (Inputs and
  /// Tables included); both report unsaved changes to [_pending].
  Widget _panelFor(String? key, AppConfigNode? node, {required bool stale, String? keySuffix, bool reselect = false}) {
    void changed(AppConfigNode tree) {
      final id = node?.id;
      _onTreeChanged(tree);
      if (id != null) _select(id);
    }

    if (node is EditorNode && _kinds != null) {
      return PiecePanel(
        key: ValueKey('piece.$key.${node.id}${keySuffix == null ? '' : '.$keySuffix'}'),
        node: node,
        kinds: _kinds!,
        service: _service,
        pending: _pending,
        onTreeChanged: changed,
      );
    }
    final owner = _placeAt(key)?.owner;
    return AppConfigDetailPanel(
      key: ValueKey('$key${keySuffix == null ? '' : '.$keySuffix'}'),
      node: node,
      root: _root,
      stale: stale,
      service: _service,
      onTreeChanged: changed,
      configForms: _configForms,
      pending: _pending,
      onDelete: owner != null && owner.form && node?.typeCode == 'DataFormElement' && node?.id != null
          ? (n) => _deleteWithUses(n, owner.id, _placeAt(key)?.container?.id)
          : null,
    );
  }

  /// Selects the menu (`viewTree`) in tree mode (the banner's "add to menu …").
  Future<void> _openMenu() async {
    if (!await _pending.mayLeave(context)) return;
    final shown = _shown;
    if (shown == null || !mounted) return;
    final i = shown.children.indexWhere((c) => c.isCollection && c.label == 'viewTree');
    if (i < 0) return;
    setState(() {
      _designer = false;
      _expandedKeys.add('root');
      _selectedKey = 'root-$i';
      _detailKey = 'root-$i';
      _detailNode = shown.children[i];
    });
  }

  /// The bar over the editor: the Tree / Designer switch while a form or a
  /// piece of one is selected (FD33 A), the unsaved changes of the piece
  /// shown, and "New form" (DS4.8).
  Widget _buildModeBar() {
    final form = _designerForm != null;
    Widget seg(String id, String text, bool active, VoidCallback onTap) => testId(
          'editor.mode.$id',
          TextButton.icon(
            onPressed: onTap,
            icon: Icon(id == 'tree' ? Icons.account_tree_outlined : Icons.dashboard_customize_outlined, size: 16),
            label: Text(text),
            style: TextButton.styleFrom(
              backgroundColor: active ? Colors.blue.shade50 : null,
              visualDensity: VisualDensity.compact,
            ),
          ),
        );
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(children: [
        const Text('Configuration', style: TextStyle(fontWeight: FontWeight.w500)),
        const SizedBox(width: 16),
        if (form) ...[
          seg('tree', 'Tree', !_designer, () => _switchMode(false)),
          seg('designer', 'Designer', _designer, () => _switchMode(true)),
        ],
        const Spacer(),
        ListenableBuilder(
          listenable: _pending,
          builder: (context, _) {
            final n = _pending.count;
            if (n == 0) return const SizedBox.shrink();
            return testId(
              'editor.pending',
              Text('● $n ${n == 1 ? 'change' : 'changes'} on ${_pending.piece}, not saved',
                  style: TextStyle(fontSize: 12, color: Colors.orange.shade900)),
            );
          },
        ),
        const SizedBox(width: 12),
        testId(
          'editor.newForm',
          TextButton.icon(
            onPressed: _editable ? _newForm : null,
            icon: const Icon(Icons.note_add_outlined, size: 16),
            label: const Text('New form'),
          ),
        ),
      ]),
    );
  }

  Widget _buildTreeHeader() {
    return Container(
      height: 36,
      color: Colors.grey.shade100,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          const Text('Config Tree',
              style: TextStyle(fontWeight: FontWeight.w500, fontSize: 13)),
          const Spacer(),
          IconButton(
            icon: const Icon(Icons.refresh, size: 16),
            tooltip: 'Reload',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: _reload,
          ),
        ],
      ),
    );
  }

  Widget _buildConflictBanner() {
    return testId(
      'treeEditor.conflict',
      Container(
        color: Colors.orange.shade100,
        padding: const EdgeInsets.all(8),
        child: Row(children: [
          const Expanded(
            child: Text('The configuration was changed elsewhere: the last step was not saved. Reload, then repeat it.',
                style: TextStyle(fontSize: 12)),
          ),
          TextButton(onPressed: _fetchTree, child: const Text('Reload')),
        ]),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      color: Colors.grey.shade200,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          const Icon(Icons.search, size: 16),
          const SizedBox(width: 6),
          Expanded(
            child: Text(_searchPattern,
                style: const TextStyle(fontFamily: 'monospace')),
          ),
          if (_matchKeys.isNotEmpty)
            Text('${_matchIndex + 1} / ${_matchKeys.length}',
                style: const TextStyle(fontSize: 12, color: Colors.grey))
          else
            const Text('no matches',
                style: TextStyle(fontSize: 12, color: Colors.red)),
          const SizedBox(width: 8),
          InkWell(
              onTap: _clearSearch, child: const Icon(Icons.close, size: 16)),
        ],
      ),
    );
  }
}

/// A dialog button with a test id.
Widget testIdButton(String id, VoidCallback onPressed, String text) =>
    testId(id, FilledButton(onPressed: onPressed, child: Text(text)));

/// A copy's code: the code with the smallest number that is new.
String suggestCopy(String code, Set<String> taken) {
  final base = code.replaceFirst(RegExp(r'\d+$'), '');
  var n = 2;
  while (taken.contains('$base$n')) {
    n++;
  }
  return '$base$n';
}

/// "New form": its code (new among the forms) and its entity (DS4.8).
class _NewFormDialog extends StatefulWidget {
  const _NewFormDialog({required this.entities, required this.taken});

  final List<String> entities;
  final Set<String> taken;

  @override
  State<_NewFormDialog> createState() => _NewFormDialogState();
}

class _NewFormDialogState extends State<_NewFormDialog> {
  final _code = TextEditingController();
  String? _entity;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  String? get _problem {
    final c = _code.text.trim();
    if (c.isEmpty) return 'A code is needed';
    if (widget.taken.contains(c)) return "'$c' is a form already";
    if (_entity == null) return 'Choose the entity';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
    return AlertDialog(
      title: const Text('New form'),
      content: SizedBox(
        width: 360,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          testId(
            'newForm.code',
            TextField(
              controller: _code,
              autofocus: true,
              decoration: InputDecoration(labelText: 'Code', errorText: _code.text.isEmpty ? null : problem),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: 12),
          testId(
            'newForm.entity',
            DropdownButtonFormField<String>(
              initialValue: _entity,
              decoration: const InputDecoration(labelText: 'Entity'),
              items: [for (final e in widget.entities) DropdownMenuItem(value: e, child: Text(e))],
              onChanged: (e) => setState(() => _entity = e),
            ),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        testId(
          'newForm.ok',
          FilledButton(
            onPressed: problem == null ? () => Navigator.pop(context, (_code.text.trim(), _entity!)) : null,
            child: const Text('Create'),
          ),
        ),
      ],
    );
  }
}
