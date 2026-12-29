import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/app_config_node.dart';
import '../widgets/test_id.dart';
import 'app_config_service.dart';
import 'app_config_tree_row.dart';
import 'app_config_detail_panel.dart';
import 'config_kinds.dart';
import 'config_node_data_source.dart';
import 'editor_tree.dart';
import 'tree_editor.dart';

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
    _configForms.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Data loading
  // ---------------------------------------------------------------------------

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
    try {
      final info = await _service.fetchSession();
      if (mounted) setState(() => _sessionInfo = info);
    } catch (_) {
      // the tooltips stay as they were
    }
  }

  // ---------------------------------------------------------------------------
  // Tree steps (renderables.md RN7.3; phase 1b-6): each is saved at once
  // as one step of the session's undo log.
  // ---------------------------------------------------------------------------

  /// The selected node's place, or null.
  TreePlace? get _place {
    final kinds = _kinds;
    final key = _selectedKey;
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

  /// Runs a step; on success shows the new tree and selects node [selectId]
  /// (when given) or the node with the selected id.
  Future<void> _step(String name, Future<AppConfigNode?> Function() run, {int? Function()? selectId}) async {
    final keepId = _place?.node.id;
    _service.nextStep = name;
    try {
      final tree = await run();
      if (tree == null || !mounted) return;
      final key = _selectedKey;
      setState(() {
        _root = tree;
        _shown = editorTree(tree, _kinds);
        _detailNode = null;
        _detailKey = null;
      });
      final id = selectId?.call() ?? keepId;
      if (id == null || !_select(id)) setState(() => _selectedKey = key);
      _refreshSession();
    } on ConfigChangeException catch (e) {
      if (!mounted) return;
      if (e.conflict) setState(() => _conflict = true);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      _focusNode.requestFocus();
    }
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
      final picked = await showInsertDialog(context,
          groups: groups, taken: _taken(place), where: 'into ${target.holder?.label ?? place.node.label}');
      if (picked == null) return;
      final (kind, code) = picked;
      int? newId;
      await _step('insert ${kindLabel(kind)} $code', () async {
        final tree = await _service.insertNode(
            parentId: target.parentId, slot: target.slot, typeCode: kind, code: code, position: target.position);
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

  VoidCallback? _historyAction(bool undo) {
    final steps = undo ? _sessionInfo.undoSteps : _sessionInfo.redoSteps;
    if (_conflict || steps.isEmpty) return null;
    return () => _step(undo ? 'undo' : 'redo', undo ? _service.undo : _service.redo);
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
    if (ok == true) await _step('restore', _service.restoreSession);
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
    if (HardwareKeyboard.instance.isAltPressed) {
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
      _showDetail(vn.key, vn.node);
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
        ),
        if (_place?.converted ?? false) const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: ConvertedHint()),
        if (_searchPattern.isNotEmpty) _buildSearchBar(),
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            itemCount: visible.length,
            itemExtent: 32,
            itemBuilder: (context, i) {
              final vn = visible[i];
              return AppConfigTreeRow(
                node: vn.node,
                depth: vn.depth,
                isSelected: vn.key == _selectedKey,
                isExpanded: _expandedKeys.contains(vn.key),
                hasChildren: vn.node.children.isNotEmpty,
                isMatch: matchKeySet.contains(vn.key),
                onTap: () {
                  setState(() => _selectedKey = vn.key);
                  _focusNode.requestFocus();
                },
                onDoubleTap: () {
                  setState(() => _selectedKey = vn.key);
                  _showDetail(vn.key, vn.node);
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
            },
          ),
        ),
      ],
    );

    final detail = _detailNode;
    final Widget detailPanel = detail is EditorNode && _kinds != null
        ? PiecePanel(
            key: ValueKey('piece.$_detailKey.${detail.id}'),
            node: detail,
            kinds: _kinds!,
            service: _service,
            onTreeChanged: (tree) {
              final id = detail.id;
              _onTreeChanged(tree);
              if (id != null) _select(id);
            },
          )
        : AppConfigDetailPanel(
            key: ValueKey(_detailKey),
            node: detail,
            root: _root,
            stale: _detailKey != _selectedKey,
            service: _service,
            onTreeChanged: _onTreeChanged,
            configForms: _configForms,
          );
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

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 600) {
          return Column(
            children: [
              Expanded(child: focusedTree),
              const Divider(height: 1, thickness: 1),
              Expanded(child: editorPanel),
            ],
          );
        }
        return Row(
          children: [
            SizedBox(width: 320, child: focusedTree),
            const VerticalDivider(width: 1, thickness: 1),
            Expanded(child: editorPanel),
          ],
          );
        },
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
            onPressed: _fetchTree,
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
