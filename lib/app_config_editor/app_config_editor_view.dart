import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/app_config_node.dart';
import '../widgets/test_id.dart';
import 'app_config_service.dart';
import 'app_config_tree_row.dart';
import 'app_config_detail_panel.dart';
import 'config_kinds.dart';
import 'config_node_data_source.dart';
import 'designer/ask_dialog.dart';
import 'designer/new_wizard_dialog.dart';
import 'designer/batch_panel.dart';
import 'designer/designer_model.dart';
import 'designer/designer_view.dart';
import 'designer/handles.dart';
import 'designer/layout_section.dart';
import 'designer/tidy_up_dialog.dart';
import 'designer/piece_menu.dart';
import 'designer/wrap_dialog.dart';
import 'editor_tree.dart';
import 'pending_edits.dart';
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

  final FocusNode _focusNode = FocusNode(debugLabel: 'config tree');
  final ScrollController _scrollController = ScrollController();

  /// Designer mode for forms (FD33 A, formDesigner.md DS3.7); a renderer
  /// or other configuration stays in tree mode while this is on.
  bool _designer = false;

  /// The unsaved property changes of the panel shown (FD34 B, FD30 A).
  final PendingEdits _pending = PendingEdits();

  /// The checker's warnings, for the canvas's ⚠ (designer mode).
  List<ConfigIssueInfo> _issues = const [];

  /// The open page of each bar (Tabs or Wizard code → Tab or Step code) for
  /// the editor session (formDesigner.md DS3.10; phase D3b): kept across
  /// saves, undo and redo, shared by the canvas and the Preview.
  final Map<String, String> _openPages = {};

  /// The multi-selection (formDesigner.md DS4.13; FD44 A, FD80 B; phase
  /// D3b): the ids of the selected pieces of one form while more than one
  /// is selected; the selected node is one of them. [_anchor] is the last
  /// piece clicked plainly or with Ctrl (Shift ranges start there).
  final Set<int> _multi = {};
  int? _anchor;

  /// The forms made by the designer's own steps "Duplicate for this place"
  /// and "New wizard from this form" (new form code → the form it started
  /// from; formDesigner.md DS4.11 G9, DS4.22; phase D4b), for the editor
  /// session: undo of such a step opens the source form, as the server's
  /// step names the new form only. Empty after a reload.
  final Map<String, String> _copiedFrom = {};

  /// The clipboard (formDesigner.md DS4.12 G8; phase D4b): the copied
  /// pieces of one page of form [formCode], in tree order, for the editor
  /// session (it survives opening another form, not a reload); a paste
  /// pastes them as they are then.
  ({List<DesignerBox> boxes, String formCode})? _clipboard;

  /// The "please check" lines of each form after a paste (DS4.12; form code
  /// → the plan's lines that are not FITS and its removed reload entries):
  /// a line goes when its piece is deleted or the admin closes it.
  final Map<String, ({List<PasteLineInfo> lines, List<String> removed})> _pleaseCheck = {};

  /// A paste that was refused, in the admin's words (shown under the
  /// designer's toolbar until the next selection or step).
  String? _pasteRefusal;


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
  /// tree and selects node [selectId] (when given) or the node with the
  /// selected id; the server's undo log knows each step's form (FD35 A,
  /// phase D2b). True when saved.
  Future<bool> _step(String name, Future<AppConfigNode?> Function() run,
      {int? Function()? selectId, List<int> Function()? selectIds}) async {
    final keepId = _place?.node.id;
    if (!await _pending.mayLeave(context)) return false;
    if (!mounted) return false;
    // an empty name: the server names the step ("create list allAddresses2")
    _service.nextStep = name.isEmpty ? null : name;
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
      final ids = selectIds?.call() ?? const <int>[];
      final id = selectId?.call() ?? ids.firstOrNull ?? keepId;
      if (id == null || !_select(id)) setState(() => _selectedKey = key);
      // several pieces stay selected after a step on all of them (DS4.13)
      if (ids.length > 1) setState(() => _multi..clear()..addAll(ids));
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

  /// Selects the node with row id [id] in the tree shown, opening its
  /// parents; a plain selection ends a multi-selection unless [keepMulti].
  bool _select(int id, {String? code, bool keepMulti = false}) {
    if (!keepMulti) {
      _multi.clear();
      _anchor = id;
    }
    _pasteRefusal = null;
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

  void _move(String direction) async {
    final place = _place;
    final m = place?.move(direction);
    if (place == null || m == null) return;
    final id = place.node.id!;
    // into or out of a container: the visibility question first (DS4.19)
    if ((direction == 'in' || direction == 'out') &&
        !await _askBeforeStep(nodeIds: [id], parentId: m.parentId, slot: m.slot, action: 'Move')) {
      return;
    }
    _step(
        m.step,
        () => m.slot == null
            ? _service.moveNode(id, parentId: m.parentId, position: m.position)
            : _service.moveNodes([id], parentId: m.parentId, slot: m.slot, position: m.position));
  }

  /// The one question before an admin's structure step that may give fields
  /// a new visibility rule (formDesigner.md DS4.19; FD48 A, FD49 A,
  /// D2-confirm 3; phase D2b): asked before Save / Discard / Stay; never on
  /// undo, redo or restore. The pieces [nodeIds] moved, or the [bindings] of
  /// a piece being added, into ([parentId], [slot]); or container
  /// [containerId] with a new rule. True: go on.
  Future<bool> _askBeforeStep({
    List<int>? nodeIds,
    List<String>? bindings,
    int? parentId,
    String? slot,
    int? containerId,
    String? expressionRef,
    String? path,
    bool? not,
    required String action,
  }) async {
    final owner = _place?.owner;
    if (owner == null || !owner.form) return true;
    StepHurtInfo hurt;
    try {
      hurt = await _service.fetchStepHurt(
          formCode: owner.code,
          nodeIds: nodeIds,
          bindings: bindings,
          parentId: parentId,
          slot: slot,
          containerId: containerId,
          expressionRef: expressionRef,
          path: path,
          not: not);
    } catch (_) {
      return true; // the question is advice: without an answer the step goes on
    }
    if (!mounted) return false;
    return askVisibility(context, hurt, action: action);
  }

  /// The limit question before inline forms' new limits are saved
  /// (formDesigner.md DS4.21; FD60 A, FD66 A; phase D4b): the stored
  /// records outside them; true: save. Never on undo, redo or restore.
  Future<bool> _askLimit(EditorNode node, int formRefId, int? min, int? max) async {
    StepHurtInfo hurt;
    try {
      hurt = await _service.fetchStepHurt(formCode: node.owner.code, formRefId: formRefId, min: min, max: max);
    } catch (_) {
      return true; // advice: without an answer the save goes on
    }
    if (!mounted) return false;
    final label = _modelOf(node.owner.id)?.label;
    final records = label == null || label.isEmpty ? 'records' : '${label[0].toLowerCase()}${label.substring(1)}s';
    return askLimit(context, hurt, code: node.label, pieces: node.label, records: records, min: min, max: max);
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
          groups: groups,
          taken: _taken(place),
          where: 'into ${target.holder?.label ?? place.node.label}',
          kinds: place.kinds,
          choices: (r) => _service.fetchChoices(r, ownerId: place.owner?.id));
      if (picked == null) return;
      final (kind, code, values) = picked;
      // a visibility rule under a container that holds fields: the question first (D2-27)
      if (kind == 'VisibilityRule' && place.owner!.form && target.holder?.id != null) {
        String? value(String type) => values.where((v) => v.typeCode == type).firstOrNull?.code;
        if (!await _askBeforeStep(
            containerId: target.holder!.id,
            expressionRef: value('VisibilityExpressionRef'),
            path: value('VisibilityRulePath'),
            not: value('VisibilityRuleNegate') == 'true',
            action: 'Insert')) {
          return;
        }
      }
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

  /// Why the selection cannot be deleted; null: it can. The only Step of a
  /// Wizard stays (formDesigner.md DS4.10 G14; phase D4b).
  String? get _deleteGreyed {
    final boxes = _selectedBoxes;
    for (final b in boxes) {
      if (b.kind != 'Step') continue;
      final wizard = b.slot?.owner;
      if (wizard != null && pagesOf(wizard).every((p) => boxes.contains(p))) {
        return 'a wizard needs a step: delete the wizard form instead';
      }
    }
    return null;
  }

  VoidCallback? get _deleteAction {
    if (_deleteGreyed != null) return null;
    if (_several) return _editable ? _deleteSelection : null;
    final place = _place;
    if (!_editable || place == null || place.readOnly || place.owner == null) return null;
    final n = place.node;
    if (n.id == null || n.id == place.owner!.id || (n is EditorNode && n.isEmptySlot)) return null;
    if (n.typeCode == 'FormContent') return null;
    // a piece of a form (a container too: the uses of every piece inside, DS4.4, a4)
    if (place.owner!.form && place.isPiece) {
      // a page: its neighbour opens afterwards (DS3.10)
      var after = place.container?.id;
      if (n.typeCode == 'Tab' || n.typeCode == 'Step') {
        final pages = [for (final c in place.container?.children ?? const <AppConfigNode>[]) if (c.typeCode == n.typeCode) c];
        final i = pages.indexWhere((c) => c.id == n.id);
        final neighbour = i + 1 < pages.length ? pages[i + 1] : (i > 0 ? pages[i - 1] : null);
        after = neighbour?.id ?? after;
      }
      return () => _deleteWithUses(n, place.owner!.id, after);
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

  /// Deletes a piece of form [formId] after showing who uses it or a piece
  /// inside it (formDesigner.md DS4.4; FD11 A; a container since D2b): the
  /// reload entries removed together with it, and the warning about Java
  /// and tests.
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
    // a container: the pieces that go with it (DS4.4, a4)
    final inside = <String>[];
    void walk(AppConfigNode c) {
      for (final k in c.children) {
        if (_kinds?.isPiece(k.typeCode) == true) inside.add(k.label);
        walk(k);
      }
    }
    walk(n);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${n.label}?'),
        content: SizedBox(
          width: 420,
          child: testId(
            'designer.delete.uses',
            Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (inside.isNotEmpty) ...[
                testId('designer.delete.inside',
                    Text('With the pieces inside (${inside.length}): ${inside.join(', ')}', style: const TextStyle(fontSize: 12))),
                const SizedBox(height: 8),
              ],
              if (cleaned.isEmpty)
                const Text('No other piece of the form reloads on it.')
              else ...[
                Text('Removed together with it (${cleaned.length}):'),
                const SizedBox(height: 4),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 180),
                  child: ListView(shrinkWrap: true, children: [
                    for (final u in cleaned)
                      Text('• reload entry of ${u.where}${u.code == n.label ? '' : ' (on ${u.code})'}',
                          style: const TextStyle(fontSize: 12)),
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

  /// Why the selected piece cannot be duplicated; null: it can (D2-24).
  String? get _duplicateGreyed {
    if (_several) {
      // a selection: copies after the last one (DS4.12, phase D4b)
      final wizard = _selectedBoxes.where((b) => b.kind == 'Wizard').firstOrNull;
      return wizard == null ? null : 'a wizard is its own form: make a new form';
    }
    final n = _place?.node;
    if (n?.typeCode == 'Wizard') return 'a wizard is its own form: make a new form';
    return null;
  }

  /// Duplicate (Ctrl+D, FD75 A, D2-16, D2-22): a copy beside the piece with
  /// the smallest free number (capacity2), no dialog; Rename (F2) for
  /// another code.
  VoidCallback? get _duplicateAction {
    final place = _place;
    if (!_editable || place == null || !place.isPiece || place.readOnly || _duplicateGreyed != null) return null;
    if (_several) return _duplicateSelection;
    final n = place.node;
    return () async {
      final before = _taken(place);
      int? newId;
      await _step('duplicate ${n.label}', () async {
        final tree = await _service.copyNode(n.id!);
        if (tree != null) {
          final after = pieceCodes(_ownerNode(editorTree(tree, _kinds), place.owner!.id), place.kinds);
          final code = after.difference(before).where((c) => c.startsWith(n.label.replaceFirst(RegExp(r'\d+$'), ''))).firstOrNull ??
              after.difference(before).firstOrNull;
          if (code != null) newId = _findId(tree, code, place.owner!.id);
        }
        return tree;
      }, selectId: () => newId);
    };
  }

  /// Ctrl+D on several selected pieces (formDesigner.md DS4.12; phase D4b):
  /// one paste of copies right after the last one, in tree order; the
  /// copies are selected afterwards.
  Future<void> _duplicateSelection() async {
    final boxes = _selectedBoxes;
    final owner = _place?.owner;
    if (boxes.length < 2 || owner == null) return;
    final last = boxes.last;
    final slot = last.slot;
    final parent = slot?.parentId;
    if (slot == null || parent == null) return;
    final before = _modelOf(owner.id)?.codes ?? const <String>{};
    var newIds = <int>[];
    await _step('duplicate ${boxes.length} pieces', () async {
      final tree = await _service.pasteNodes([for (final b in boxes) b.id!],
          parentId: parent, slot: slot.slotName, position: slot.pieces.indexOf(last) + 1);
      if (tree != null) newIds = _newPieces(tree, owner.id, before);
      return tree;
    }, selectIds: () => newIds);
  }

  /// The ids of the pieces of form [formId] in [tree] whose codes are not
  /// in [before], in tree order (the copies of a paste).
  List<int> _newPieces(AppConfigNode tree, int formId, Set<String> before) {
    final kinds = _kinds;
    if (kinds == null) return const [];
    final form = _readModel(kinds, editorTree(tree, kinds), formId);
    return [for (final b in form?.allBoxes ?? const <DesignerBox>[]) if (b.id != null && !before.contains(b.code)) b.id!];
  }

  /// The id of form [code] in [tree]; null: no such form.
  int? _formIdIn(AppConfigNode? tree, String code) {
    final forms = tree?.children.where((c) => c.isCollection && c.label == 'dataForms').firstOrNull;
    return forms?.children.where((f) => f.label == code).firstOrNull?.id;
  }

  /// The id of the content slot of form [code] in [tree] (what opening a
  /// form selects), else the form's id; null: no such form.
  int? _openFormId(AppConfigNode? tree, String code) {
    final id = _formIdIn(tree, code);
    if (id == null || tree == null || _kinds == null) return id;
    final forms = editorTree(tree, _kinds).children.where((c) => c.isCollection && c.label == 'dataForms').firstOrNull;
    final form = forms?.children.where((f) => f.id == id).firstOrNull;
    return form?.children.where((c) => c.typeCode == 'FormContent' && c.id != null).firstOrNull?.id ?? id;
  }

  /// "New wizard from this form" as a menu entry (the form's right-click
  /// menu; DS4.22, D4b); greyed on a wizard form.
  PieceMenuEntry _newWizardEntry(AppConfigNode form) => PieceMenuEntry(
        id: 'newWizard',
        label: 'New wizard from this form',
        greyed: form.formIsWizard ? 'it is a wizard already' : null,
        action: _editable ? () => _newWizard(form) : null,
      );

  /// "New wizard from this form" (formDesigner.md DS4.22; FD54 A; phase
  /// D4b): the server's proposal in the dialog, then one step; the new form
  /// opens, undo opens [form] again (remembered as its source).
  Future<void> _newWizard(AppConfigNode form) async {
    final id = form.id;
    if (id == null || !_editable) return;
    if (!await _pending.mayLeave(context)) return;
    WizardProposalInfo proposal;
    try {
      proposal = await _service.fetchWizardProposal(id);
    } catch (e) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text('$e')));
      return;
    }
    if (!mounted) return;
    final forms = _root?.children.where((c) => c.isCollection && c.label == 'dataForms').firstOrNull;
    final taken = {for (final f in forms?.children ?? const <AppConfigNode>[]) f.label};
    final choice = await showNewWizardDialog(context, formCode: form.label, proposal: proposal, taken: taken);
    if (choice == null || !mounted) return;
    int? newId;
    final ok = await _step('new wizard ${choice.code} from ${form.label}', () async {
      final tree = await _service.newWizardFromForm(id, code: choice.code, label: choice.label, steps: choice.steps);
      newId = _openFormId(tree, choice.code);
      return tree;
    }, selectId: () => newId);
    if (ok) _copiedFrom[choice.code] = form.label;
  }

  /// "use for ＋ Add of a list" (formDesigner.md DS4.10; phase D4b): the
  /// wizard form [formCode] becomes the add form of menu entry [list]; one step.
  Future<void> _useForAdd(String formCode, AppConfigNode list) async {
    final id = list.id;
    if (id == null) return;
    await _step('use $formCode for ＋ Add of ${list.label}',
        () => _service.setChildValues(id, values: [ChildValueInput.text('ViewNodeAddFormRef', formCode)]));
  }

  /// Opens form [code] in the designer (its content selected), after the
  /// leave question (a double-click on inline forms, DS4.21; D4b).
  Future<void> _openForm(String code) async {
    final id = _openFormId(_root, code);
    if (id == null || !await _pending.mayLeave(context) || !mounted) return;
    _select(id);
  }

  /// "Duplicate for this place" (formDesigner.md DS4.11; FD15 A, FD44 A;
  /// phase D4b): asks the new code (the smallest free number among the
  /// forms, `employmentForm2`), copies form [formCode] and points only
  /// the use row of [use] at the copy, one step; the copy opens.
  Future<void> _duplicateForPlace(String formCode, ConfigUseInfo use) async {
    final row = use.nodeId;
    if (row == null || !_editable) return;
    if (!await _pending.mayLeave(context)) return;
    final forms = _root?.children.where((c) => c.isCollection && c.label == 'dataForms').firstOrNull;
    final taken = {for (final f in forms?.children ?? const <AppConfigNode>[]) f.label};
    final place = use.holderCode ?? use.ownerCode ?? 'this place';
    if (!mounted) return;
    final code = await showCodeDialog(context,
        title: 'Duplicate $formCode for $place', initial: suggestCopy(formCode, taken), taken: taken);
    if (code == null || !mounted) return;
    int? newId;
    final ok = await _step('duplicate $formCode for $place', () async {
      final tree = await _service.duplicateFormForPlace(row, newCode: code);
      newId = _openFormId(tree, code);
      return tree;
    }, selectId: () => newId);
    if (ok) _copiedFrom[code] = formCode;
  }

  /// The renderer or form node [ownerId] in the editor tree [shown].
  AppConfigNode _ownerNode(AppConfigNode shown, int ownerId) {
    AppConfigNode? hit;
    void walk(AppConfigNode n) {
      if (hit != null) return;
      if (n.id == ownerId && (n.isEntityRenderer || n.typeCode == 'DataForm')) {
        hit = n;
        return;
      }
      for (final c in n.children) {
        walk(c);
      }
    }
    walk(shown);
    return hit ?? shown;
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

  /// The step undo (or redo) takes next, with its form or renderer from
  /// the server (FD35 A; phase D2b: the editor keeps no books of its own,
  /// so a property saved from a panel counts too); null: none.
  ConfigEditStepInfo? _nextTarget(bool undo) {
    final steps = undo ? _sessionInfo.undo : _sessionInfo.redo;
    return steps.firstOrNull;
  }

  /// The next step is on another renderer or form than the selection's.
  bool _elsewhere(ConfigEditStepInfo? t) =>
      t != null && t.targetKind != 'NONE' && t.targetId != null && t.targetId != _place?.owner?.id;

  String? _historyTip(bool undo) {
    final steps = undo ? _sessionInfo.undoSteps : _sessionInfo.redoSteps;
    final t = _nextTarget(undo);
    if (steps.isEmpty || !_elsewhere(t)) return null;
    return '${undo ? 'Undo' : 'Redo'}: ${steps.first} · ${t!.targetCode}';
  }

  /// Undo or redo (FD24 A, FD29 A, FD35 A): when the step is on another
  /// renderer or form, the first press opens it and selects its piece (a
  /// renderer: in tree mode), the second undoes it; nothing changes unseen.
  /// Never asks the visibility question (DS4.19).
  VoidCallback? _historyAction(bool undo) {
    final steps = undo ? _sessionInfo.undoSteps : _sessionInfo.redoSteps;
    if (_conflict || steps.isEmpty) return null;
    return () async {
      final t = _nextTarget(undo);
      // a form the designer made (Duplicate for this place, New wizard from
      // this form): undo opens the form it started from, redo the copy
      // again, also when the copy is gone (DS4.11 G9; phase D4b)
      final copied = t?.targetCode == null ? null : _copiedFrom[t!.targetCode];
      if (copied != null && (undo ? _formIdIn(_root, t!.targetCode!) != null : _formIdIn(_root, t!.targetCode!) == null)) {
        final ok = await _step(undo ? 'undo' : 'redo', undo ? _service.undo : _service.redo,
            selectId: () => undo ? _openFormId(_root, copied) : _openFormId(_root, t.targetCode!));
        if (ok && mounted && undo) {
          final id = _openFormId(_root, copied);
          if (id != null) _select(id);
        }
        return;
      }
      if (_elsewhere(t)) {
        if (!await _pending.mayLeave(context)) return;
        if (!mounted) return;
        if (!t!.nodeIds.any(_select)) _select(t.targetId!);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
            content: testId('treeEditor.historyNote',
                Text('"${steps.first}" is on ${t.targetCode}: press again to ${undo ? 'undo' : 'redo'} it.'))));
        _focusNode.requestFocus();
        return;
      }
      await _step(undo ? 'undo' : 'redo', undo ? _service.undo : _service.redo,
          selectId: () => t?.nodeIds.firstOrNull);
    };
  }

  /// The right-click menu of piece [id] (canvas box or tree row; DS4.14,
  /// DS4.17): selects it first, then Delete, Duplicate, Rename, and for a
  /// Table or inline forms the kind change, greyed with the server's reason.
  Future<void> _pieceMenu(int id, Offset at) async {
    if (_place?.node.id != id) {
      if (!await _pending.mayLeave(context)) return;
      // a right-click on a piece of the selection keeps it (DS4.13)
      if (!mounted || !_select(id, keepMulti: _multi.length > 1 && _multi.contains(id))) return;
    }
    final place = _place;
    if (place == null || !place.isPiece) return;
    final n = place.node;
    // a Table is stored as a DataFormElement of type GRID
    final isTable = n.typeCode == 'Table' || (n.typeCode == 'DataFormElement' && n.typeValue == 'GRID');
    final to = isTable ? 'FormRef' : (n.typeCode == 'FormRef' ? 'Table' : null);
    KindChangeInfo? change;
    if (to != null && place.owner!.form) {
      try {
        change = await _service.fetchKindChange(id, to);
      } catch (e) {
        change = KindChangeInfo(allowed: false, reason: '$e');
      }
    }
    if (!mounted) return;
    await showPieceMenu(context, at, [
      PieceMenuEntry(id: 'delete', label: 'Delete', shortcut: 'Del', action: _deleteAction, greyed: _deleteGreyed),
      PieceMenuEntry(
          id: 'duplicate', label: 'Duplicate', shortcut: 'Ctrl+D', action: _duplicateAction, greyed: _duplicateGreyed),
      PieceMenuEntry(id: 'rename', label: 'Rename', shortcut: 'F2', action: _renameAction),
      PieceMenuEntry(id: 'copy', label: 'Copy', shortcut: 'Ctrl+C', action: _copy, greyed: _copyGreyed),
      PieceMenuEntry(
          id: 'paste',
          label: _clipboard == null ? 'Paste' : 'Paste ${_clipboard!.boxes.length} ${_clipboard!.boxes.length == 1 ? 'piece' : 'pieces'}',
          shortcut: 'Ctrl+V',
          action: _editable ? _paste : null,
          greyed: _pasteGreyed),
      ..._moveToPageEntry(at),
      ..._wrapEntries(),
      ..._unwrapEntry(),
      if (to != null && change != null)
        PieceMenuEntry(
          id: to == 'FormRef' ? 'changeToInlineForms' : 'changeToTable',
          label: to == 'FormRef' ? 'Change to inline forms' : 'Change to table',
          greyed: change.allowed ? null : (change.reason ?? 'not possible'),
          action: _editable ? () => _changeKind(n, to, change!) : null,
        ),
    ]);
  }

  // ---------------------------------------------------------------------------
  // Copy and paste (formDesigner.md DS4.12; FD20 A, FD44 A, FD80 B; phase D4b)
  // ---------------------------------------------------------------------------

  /// Why Copy is greyed; null: it can copy the selection.
  String? get _copyGreyed {
    final place = _place;
    if (place == null || !place.isPiece || place.owner == null) return 'select a piece';
    if (!place.owner!.form) return 'copy and paste works between forms';
    if (_selectedBoxes.isEmpty) return 'select a piece';
    return null;
  }

  /// Ctrl+C: the selection of the open page, in tree order, for the editor session.
  void _copy() {
    final greyed = _copyGreyed;
    if (greyed != null) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(greyed)));
      return;
    }
    final boxes = _selectedBoxes;
    setState(() => _clipboard = (boxes: boxes, formCode: _place!.owner!.code));
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: testId('designer.copied', Text('${boxes.length} ${boxes.length == 1 ? 'piece' : 'pieces'} copied'))));
  }

  /// The first slot of [box] that takes pieces (as Enter): a Tabs → its
  /// open Tab's page, a Wizard → its open Step's page.
  DesignerSlot? _intoSlot(DesignerBox box) {
    if (isPageBar(box)) {
      final page = openPageOf(box, _place?.node.id, _openPages);
      return page == null ? null : _intoSlot(page);
    }
    int order(DesignerSlot s) => switch (s.name) { 'content' => 0, 'children' => 1, _ => 2 };
    final slots = [...box.slots]..sort((a, b) => order(a).compareTo(order(b)));
    return slots.where((s) => s.holds != PlaceHolds.none).firstOrNull;
  }

  /// Where Ctrl+V pastes (DS4.12 G7): into the first slot of the selected
  /// container (a selected slot itself, the form: its content), else right
  /// after the selected piece; null: no form selected.
  ({DesignerSlot slot, int? position})? get _pasteTarget {
    final owner = _place?.owner;
    if (owner == null || !owner.form) return null;
    final form = _modelOf(owner.id);
    if (form == null) return null;
    final id = _place!.node.id;
    final selectedSlot = form.slotById(id);
    if (selectedSlot != null) return (slot: selectedSlot, position: null);
    final box = form.box(id);
    if (box == null) {
      final content = form.content;
      return content == null ? null : (slot: content, position: null);
    }
    final into = box.slots.isEmpty ? null : _intoSlot(box);
    if (into != null) return (slot: into, position: null);
    final slot = box.slot;
    if (slot == null) return null;
    return (slot: slot, position: slot.pieces.indexOf(box) + 1);
  }

  /// Why the clipboard cannot be pasted into [slot] (decided from the kind
  /// descriptions, without a request); null: it fits.
  String? _pasteGreyedAt(DesignerSlot slot) {
    final boxes = _clipboard?.boxes;
    if (boxes == null || boxes.isEmpty) return 'nothing copied';
    for (final b in boxes) {
      final v = placeVerdict(slot, Placing(kind: b.kind, label: '${kindLabel(b.kind)} ${b.code}', moving: b, actionType: b.actionType));
      if (v.ok) continue;
      if (b.kind == 'Tab' && slot.holds != PlaceHolds.tabs) return 'a tab stands only in a tab bar';
      if (b.kind == 'Step' && slot.holds != PlaceHolds.steps) return 'a step stands only in a wizard';
      return v.reason;
    }
    return null;
  }

  String? get _pasteGreyed {
    if (_clipboard == null) return 'nothing copied';
    final target = _pasteTarget;
    if (target == null) return 'select a place in a form';
    return _pasteGreyedAt(target.slot);
  }

  /// Ctrl+V / the menu's Paste at the target of [_pasteTarget].
  Future<void> _paste() async {
    final greyed = _pasteGreyed;
    final target = _pasteTarget;
    if (greyed != null || target == null) {
      setState(() => _pasteRefusal = greyed);
      return;
    }
    await _pasteAt(target.slot, target.position);
  }

  /// Pastes the clipboard into [slot] at [position] (null: the end): the
  /// plan first (refused: its reason under the toolbar; a deleted source:
  /// copy again), the visibility question, then one step; the plan's
  /// lines become the form's "please check" list.
  Future<void> _pasteAt(DesignerSlot slot, int? position) async {
    final clip = _clipboard;
    final parent = slot.parentId;
    final owner = _place?.owner;
    if (clip == null || parent == null || owner == null || !owner.form || !_editable) return;
    final greyed = _pasteGreyedAt(slot);
    if (greyed != null) {
      setState(() => _pasteRefusal = greyed);
      return;
    }
    if (!await _pending.mayLeave(context)) return;
    final ids = [for (final b in clip.boxes) b.id!];
    PastePlanInfo plan;
    try {
      plan = await _service.fetchPastePlan(ids, parentId: parent, slot: slot.slotName, position: position);
    } catch (e) {
      if (!mounted) return;
      final text = '$e';
      setState(() => _pasteRefusal = text.contains('no longer exists')
          ? 'description was deleted since you copied it: copy again'
          : text.replaceFirst('Exception: ', ''));
      return;
    }
    if (!mounted) return;
    if (!plan.allowed) {
      setState(() => _pasteRefusal = plan.reason ?? 'it cannot be pasted here');
      return;
    }
    setState(() => _pasteRefusal = null);
    final bindings = [for (final b in clip.boxes) for (final x in [b, ...b.inside]) if (x.isInput && x.binding != null) x.binding!];
    if (!await _askBeforeStep(bindings: bindings, parentId: parent, slot: slot.slotName, action: 'Paste')) return;
    final before = _modelOf(owner.id)?.codes ?? const <String>{};
    var newIds = <int>[];
    final ok = await _step('', () async {
      final tree = await _service.pasteNodes(ids, parentId: parent, slot: slot.slotName, position: position);
      if (tree != null) newIds = _newPieces(tree, owner.id, before);
      return tree;
    }, selectIds: () => newIds);
    if (!ok || !mounted) return;
    final lines = [for (final l in plan.pieces) if (l.line != 'FITS') l];
    if (lines.isNotEmpty || plan.removedReloads.isNotEmpty) {
      setState(() => _pleaseCheck[owner.code] = (lines: lines, removed: plan.removedReloads));
    }
  }

  /// The "please check" list of form [formCode] without the lines whose
  /// piece is gone (DS4.12).
  ({List<PasteLineInfo> lines, List<String> removed})? _checksOf(String formCode, DesignerForm? form) {
    final c = _pleaseCheck[formCode];
    if (c == null) return null;
    final codes = form?.codes ?? const <String>{};
    final lines = [for (final l in c.lines) if (codes.contains(l.code)) l];
    if (lines.isEmpty && c.removed.isEmpty) return null;
    return (lines: lines, removed: c.removed);
  }

  /// Closes line [code] (null: the whole list) of form [formCode].
  void _closeCheck(String formCode, String? code) {
    final c = _pleaseCheck[formCode];
    if (c == null) return;
    setState(() {
      if (code == null) {
        _pleaseCheck.remove(formCode);
      } else {
        _pleaseCheck[formCode] = (lines: [for (final l in c.lines) if (l.code != code) l], removed: c.removed);
      }
    });
  }

  /// The designer's model of form [formId] (a form of the tree shown), for
  /// the menu's pages and the selection's rules; null: none.
  DesignerForm? _modelOf(int? formId) {
    final kinds = _kinds;
    final shown = _shown;
    if (kinds == null || shown == null || formId == null) return null;
    final key = (identityHashCode(shown), identityHashCode(kinds), formId);
    if (key == _modelKey) return _model;
    _modelKey = key;
    return _model = _readModel(kinds, shown, formId);
  }

  Object? _modelKey;
  DesignerForm? _model;

  DesignerForm? _readModel(ConfigKinds kinds, AppConfigNode shown, int formId) {
    final forms = shown.children.where((c) => c.isCollection && c.label == 'dataForms').firstOrNull;
    final node = forms?.children.where((f) => f.id == formId).firstOrNull;
    return node == null ? null : designerForm(node, kinds: kinds, root: shown);
  }

  /// The ids of the selected pieces, in tree order: the multi-selection
  /// (DS4.13) or the selected piece.
  List<int> get _selectedIds {
    final id = _place?.node.id;
    if (id == null) return const [];
    if (_multi.length > 1 && _multi.contains(id)) {
      final form = _modelOf(_place?.owner?.id);
      if (form != null) {
        final ids = [for (final b in form.allBoxes) if (b.id != null && _multi.contains(b.id)) b.id!];
        if (ids.length > 1) return ids;
      }
    }
    return [id];
  }

  /// More than one piece is selected.
  bool get _several => _selectedIds.length > 1;

  /// Ctrl+click ([range] false) or Shift+click on piece [id] (DS4.13, phase
  /// D3b): Ctrl adds or removes it; Shift selects the pieces from the anchor
  /// to it in their place (same parent, in order). A piece of another form,
  /// of another parent (Shift) or on a page that is not open acts as a plain
  /// click (FD80 B).
  Future<void> _selectMore(int id, {required bool range}) async {
    final current = _place?.node.id;
    final form = _modelOf(_place?.owner?.id);
    final box = form?.box(id);
    if (form == null || box == null || current == null || form.box(current) == null || current == id && !range) {
      if (current != id) await _selectGuarded(id);
      return;
    }
    final here = pagesShowing(form, current);
    final there = pagesShowing(form, id);
    final otherPage = there.entries.any((e) => here[e.key] != null && here[e.key] != e.value) ||
        there.entries.any((e) => (_openPages[e.key] ?? pagesOf(form.boxByCode(e.key)!).first.code) != e.value);
    if (otherPage) {
      await _selectGuarded(id);
      return;
    }
    if (!await _pending.mayLeave(context)) return;
    if (!mounted) return;
    if (range) {
      final anchor = form.box(_anchor ?? current) ?? form.box(current)!;
      if (anchor.slot == null || !identical(anchor.slot, box.slot)) {
        _select(id);
        return;
      }
      final pieces = box.slot!.pieces;
      final a = pieces.indexOf(anchor);
      final b = pieces.indexOf(box);
      final ids = [for (final p in pieces.sublist(a < b ? a : b, (a < b ? b : a) + 1)) if (p.id != null) p.id!];
      final keep = _anchor;
      _select(id, keepMulti: true);
      setState(() {
        _multi
          ..clear()
          ..addAll(ids);
        _anchor = keep;
      });
      return;
    }
    if (!_multi.contains(current)) {
      _multi
        ..clear()
        ..add(current);
    }
    if (_multi.contains(id)) {
      _multi.remove(id);
      final next = _multi.lastOrNull;
      if (next != null) _select(next, keepMulti: true);
      if (_multi.length < 2) _multi.clear();
    } else {
      _multi.add(id);
      _anchor = id;
      _select(id, keepMulti: true);
    }
    setState(() {});
  }

  /// Ends a multi-selection (Esc); the selected piece stays.
  void _clearSelection() {
    if (_multi.isEmpty) return;
    setState(_multi.clear);
  }

  /// The selected pieces of the designer's form as boxes, in tree order.
  List<DesignerBox> get _selectedBoxes {
    final form = _modelOf(_place?.owner?.id);
    if (form == null) return const [];
    return [for (final id in _selectedIds) form.box(id)].whereType<DesignerBox>().toList();
  }

  /// Deletes the selected pieces (DS4.13, phase D3b): one dialog listing the
  /// uses of each, then one step; afterwards the parent of the first is
  /// selected.
  Future<void> _deleteSelection() async {
    final boxes = _selectedBoxes;
    final owner = _place?.owner;
    if (boxes.length < 2 || owner == null || !_editable) return;
    if (!await _pending.mayLeave(context)) return;
    final uses = <String, List<ConfigUseInfo>>{};
    for (final b in boxes) {
      try {
        uses[b.code] = await _service.fetchConfigUses(b.code, formId: owner.id);
      } catch (_) {
        uses[b.code] = const [];
      }
    }
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${boxes.length} pieces?'),
        content: SizedBox(
          width: 440,
          child: testId(
            'designer.delete.uses',
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: ListView(shrinkWrap: true, children: [
                for (final b in boxes) ...[
                  Text(b.code, style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (b.inside.isNotEmpty)
                    Text('  with the pieces inside: ${b.inside.map((i) => i.code).join(', ')}', style: const TextStyle(fontSize: 12)),
                  if (uses[b.code]!.isEmpty)
                    const Text('  No other piece of the form reloads on it.', style: TextStyle(fontSize: 12))
                  else
                    for (final u in uses[b.code]!)
                      Text(u.cleanedUp ? '  • reload entry of ${u.where} removed together with it' : '  • used by ${u.where}',
                          style: const TextStyle(fontSize: 12)),
                  const SizedBox(height: 6),
                ],
                Text('Java code and UI tests may name them too; the server cannot see them, so check them.',
                    style: TextStyle(fontSize: 12, color: Colors.orange.shade900)),
                const SizedBox(height: 4),
                const Text('One Undo brings them all back.', style: TextStyle(fontSize: 12)),
              ]),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          testIdButton('treeEditor.delete.ok', () => Navigator.pop(context, true), 'Delete'),
        ],
      ),
    );
    if (ok != true) return;
    // the place they stood in (as a single delete selects its container)
    final parent = boxes.first.slot?.id ?? boxes.first.slot?.owner?.id ?? owner.id;
    await _step('delete ${boxes.length} pieces', () => _service.deleteNodes([for (final b in boxes) b.id!]),
        selectId: () => parent);
  }

  /// Alt+↑ / Alt+↓ on several pieces of one place (FD55 A): they move as one
  /// block by one place, the position counted without them (the server's
  /// order rule).
  void _moveSeveral(String direction) {
    final boxes = _selectedBoxes;
    if (boxes.length < 2 || !_editable) return;
    final slot = boxes.first.slot;
    if (slot == null || slot.parentId == null || boxes.any((b) => !identical(b.slot, slot))) return;
    final pieces = slot.pieces;
    final moved = boxes.toSet();
    final first = pieces.indexOf(boxes.first);
    final last = pieces.indexOf(boxes.last);
    final othersBeforeFirst = pieces.sublist(0, first).where((p) => !moved.contains(p)).length;
    final othersBeforeLast = pieces.sublist(0, last).where((p) => !moved.contains(p)).length;
    final others = pieces.length - moved.length;
    final int position;
    if (direction == 'up') {
      if (othersBeforeFirst == 0) return;
      position = othersBeforeFirst - 1;
    } else if (direction == 'down') {
      if (othersBeforeLast >= others) return;
      position = othersBeforeLast + 1;
    } else {
      return;
    }
    final ids = [for (final b in boxes) b.id!];
    _step('move ${ids.length} pieces $direction',
        () => _service.moveNodes(ids, parentId: slot.parentId!, slot: slot.slotName, position: position),
        selectIds: () => ids);
  }

  /// The bar over the canvas while several pieces are selected (DS4.13):
  /// "3 selected · Wrap in ▸ · Move to tab ▸ · Delete".
  Widget? _selectionBar() {
    final boxes = _selectedBoxes;
    if (boxes.length < 2) return null;
    Widget button(String id, String text, void Function(Offset at)? onTap) => testId(
          'designer.selectionBar.$id',
          Builder(
            builder: (context) => TextButton(
              onPressed: onTap == null
                  ? null
                  : () {
                      final box = context.findRenderObject() as RenderBox;
                      onTap(box.localToGlobal(Offset(0, box.size.height)));
                    },
              child: Text(text),
            ),
          ),
        );
    final move = _moveToPageEntry(Offset.zero).firstOrNull;
    return testId(
      'designer.selectionBar',
      Container(
        color: Colors.blue.shade50,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
          Text('${boxes.length} selected', style: const TextStyle(fontWeight: FontWeight.w600)),
          button('wrap', 'Wrap in ▸', _editable ? (at) => _wrapMenu(at) : null),
          if (move != null) button('moveToPage', move.label, _editable ? (at) => _moveToPageEntry(at).first.action?.call() : null),
          button('delete', 'Delete', _editable && _deleteGreyed == null ? (_) => _deleteSelection() : null),
        ]),
      ),
    );
  }

  /// The batch panel of a multi-selection (DS4.13).
  Widget _batchPanel(List<DesignerBox> boxes) => BatchPanel(
        key: ValueKey('batch.${boxes.map((b) => b.id).join(',')}.${_root?.configVersion}'),
        boxes: boxes,
        pending: _pending,
        save: (name, values) {
          final ids = [for (final b in boxes) b.id!];
          return _step(name, () => _service.setNodesValues(ids, values), selectIds: () => ids);
        },
      );

  /// "Move to tab ▸" / "Move to step ▸" (DS3.10, phase D3b): the pages of
  /// the bars of the form, the nearest bar above the piece first; grouped by
  /// bar when the form has several; the piece's own page greyed, a page the
  /// pieces do not fit greyed with the reason.
  List<PieceMenuEntry> _moveToPageEntry(Offset at) {
    final owner = _place?.owner;
    final form = owner != null && owner.form ? _modelOf(owner.id) : null;
    final ids = _selectedIds;
    final boxes = [for (final id in ids) form?.box(id)].whereType<DesignerBox>().toList();
    if (form == null || boxes.isEmpty) return const [];
    final bars = form.allBoxes.where(isPageBar).where((bar) => !boxes.any((b) => identical(b, bar) || b.inside.contains(bar))).toList();
    if (bars.isEmpty || boxes.any((b) => b.isPage)) return const [];
    // the nearest bar above the first piece comes first
    DesignerBox? nearest;
    for (DesignerSlot? s = boxes.first.slot; s != null; s = s.up) {
      final o = s.owner;
      if (o != null && isPageBar(o)) {
        nearest = o;
        break;
      }
    }
    if (nearest != null) bars
      ..remove(nearest)
      ..insert(0, nearest);
    final steps = bars.first.kind == 'Wizard';
    return [
      PieceMenuEntry(
        id: 'moveToPage',
        label: steps ? 'Move to step ▸' : 'Move to tab ▸',
        action: !_editable ? null : () => _moveToPageMenu(at, form, bars, boxes),
      ),
    ];
  }

  Future<void> _moveToPageMenu(Offset at, DesignerForm form, List<DesignerBox> bars, List<DesignerBox> boxes) async {
    final entries = <PieceMenuEntry>[];
    for (final bar in bars) {
      if (bars.length > 1) {
        entries.add(PieceMenuEntry(id: 'moveToPage.bar.${bar.code}', label: '${kindLabel(bar.kind)} ${bar.code}', greyed: ''));
      }
      for (final page in pagesOf(bar)) {
        final content = page.slots.where((s) => s.holds == PlaceHolds.fields).firstOrNull;
        String? greyed;
        if (boxes.every((b) => holdsNode(page, b.id))) {
          greyed = boxes.length == 1 ? 'it stands here' : 'they stand here';
        } else if (content == null) {
          greyed = 'no place for pieces';
        } else {
          for (final b in boxes) {
            final v = placeVerdict(content, Placing(kind: b.kind, label: '${kindLabel(b.kind)} ${b.code}', moving: b, actionType: b.actionType));
            if (!v.ok) {
              greyed = v.reason;
              break;
            }
          }
        }
        final label = page.label == null || page.label!.trim().isEmpty ? page.code : page.label!;
        entries.add(PieceMenuEntry(
          id: 'moveToPage.${page.code}',
          label: '${bar.kind == 'Wizard' ? '${pagesOf(bar).indexOf(page) + 1} ' : ''}$label',
          greyed: greyed,
          action: () => _moveToPage(bar, page, boxes),
        ));
      }
    }
    if (!mounted) return;
    await showPieceMenu(context, at, entries);
  }

  /// Moves [boxes] to the end of [page] (one step, the visibility question
  /// first); the page opens with the moved pieces selected.
  Future<void> _moveToPage(DesignerBox bar, DesignerBox page, List<DesignerBox> boxes) async {
    final ids = [for (final b in boxes) b.id!];
    final pageId = page.id;
    if (pageId == null) return;
    if (!await _askBeforeStep(nodeIds: ids, parentId: pageId, slot: 'content', action: 'Move')) return;
    final what = boxes.length == 1 ? boxes.single.code : '${boxes.length} pieces';
    await _step('move $what to ${bar.kind == 'Wizard' ? 'step' : 'tab'} ${page.code}', () async {
      final tree = await _service.moveNodes(ids, parentId: pageId, slot: 'content', position: null);
      // the page opens with the moved pieces selected
      if (tree != null) _openPages[bar.code] = page.code;
      return tree;
    }, selectIds: () => ids);
  }

  /// After a container's rule was saved (DS4.3, FD52 A): the tidy-up the
  /// server proposes, if any; Apply is its own step.
  Future<void> _tidyUp(int containerId) async {
    RuleTidyUpInfo info;
    try {
      info = await _service.fetchRuleTidyUp(containerId);
    } catch (_) {
      return; // no proposal then; the rule is saved
    }
    if (!info.proposes || !mounted) return;
    final box = _modelOf(_place?.owner?.id)?.box(containerId);
    final what = box == null ? 'it' : '${box.kind} ${box.code}';
    if (!await showTidyUpDialog(context, what, info) || !mounted) return;
    await _step('tidy rules under $what', () => _service.applyRuleTidyUp(containerId), selectId: () => containerId);
  }

  /// The layout and hints of [node] in its panel (DS4.6; D3b): for a Box
  /// its children's layout, for a Group / Tab / Step its content's, for a
  /// selected content slot (the form's too) that slot's; the hints of a
  /// piece in its parent's layout; a Group's title. Null outside a form.
  Widget? _layoutSection(int? formId, int? nodeId) {
    final form = _modelOf(formId);
    if (form == null || nodeId == null) return null;
    final box = form.box(nodeId);
    DesignerSlot? slot;
    int? owner;
    String? slotName;
    if (box != null && box.kind == 'Box') {
      slot = box.slots.where((s) => s.children).firstOrNull;
      owner = box.id;
    } else if (box != null && const {'Group', 'Tab', 'Step'}.contains(box.kind)) {
      slot = box.slots.where((s) => s.name == 'content').firstOrNull;
      owner = box.id;
      slotName = 'content';
    } else if (box == null) {
      slot = form.slotById(nodeId);
      if (slot != null && slot.name != 'content') slot = null;
      owner = slot?.formContent == true ? form.id : slot?.ownerId;
      slotName = 'content';
    }
    if (box == null && slot == null) return null;
    return LayoutSection(
      key: ValueKey('layout.$nodeId.${identityHashCode(_shown)}'),
      service: _service,
      readOnly: !_editable,
      slot: slot,
      layoutOwnerId: owner,
      slotName: slotName,
      piece: box,
      step: (name, run) => _step(name, run),
    );
  }

  /// The Wrap menu of the selection bar (DS4.3).
  Future<void> _wrapMenu(Offset at) => showPieceMenu(context, at, _wrapEntries());

  /// "Wrap in Group / Box / Grid / Tabs" for the selection (DS4.3, phase
  /// D3b), greyed with the server's reasons (K3).
  List<PieceMenuEntry> _wrapEntries() {
    final boxes = _selectedBoxes;
    if (boxes.isEmpty) return const [];
    return [
      for (final k in wrapKinds)
        PieceMenuEntry(
          id: 'wrap.$k',
          label: 'Wrap in $k',
          shortcut: k == 'Group' ? 'Ctrl+G' : null,
          greyed: wrapGreyed(boxes, k),
          action: _editable ? () => _wrap(k) : null,
        ),
    ];
  }

  /// "Unwrap" for a selected Group, Box, Tabs or Wizard; greyed on a Tab or a Step (FD51 A).
  List<PieceMenuEntry> _unwrapEntry() {
    if (_several) return const [];
    final box = _selectedBoxes.firstOrNull;
    if (box == null || !const {'Group', 'Box', 'Tabs', 'Wizard', 'Tab', 'Step'}.contains(box.kind)) return const [];
    return [
      PieceMenuEntry(id: 'unwrap', label: 'Unwrap', greyed: unwrapGreyed(box), action: _editable ? () => _unwrap(box) : null),
    ];
  }

  /// Wraps the selection in [kind] (DS4.3): its small dialog, then one step;
  /// the new container is selected afterwards.
  Future<void> _wrap(String kind) async {
    final boxes = _selectedBoxes;
    final owner = _place?.owner;
    if (owner == null || boxes.isEmpty) return;
    final greyed = wrapGreyed(boxes, kind);
    if (greyed != null) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(greyed)));
      return;
    }
    if (!await _pending.mayLeave(context)) return;
    if (!mounted) return;
    final values = await showWrapDialog(context, kind);
    if (values == null || !mounted) return;
    final form = _modelOf(owner.id);
    final code = newCode(switch (kind) { 'Group' => 'group', 'Box' => 'box', 'Grid' => 'grid', _ => 'tabs' }, form?.codes ?? const {});
    final ids = [for (final b in boxes) b.id!];
    int? newId;
    final ok = await _step('wrap in $kind', () async {
      final tree = await _service.wrapNodes(ids, kind: kind, code: code, values: values);
      newId = _findId(tree, code, owner.id);
      return tree;
    }, selectId: () => newId);
    // tables of a filling page lose their height share (DS4.6)
    if (ok && mounted && form != null && boxes.any((b) => handlesOf(form, b).height)) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
          content: testId('designer.wrap.heightNotice',
              Text("The tables inside $code keep their own height: they no longer share the window's height."))));
    }
  }

  /// Unwraps [box] after the confirmation naming what goes (DS4.3, FD56 A);
  /// its pieces are selected afterwards.
  Future<void> _unwrap(DesignerBox box) async {
    final greyed = unwrapGreyed(box);
    if (greyed != null || box.id == null) return;
    if (!await _pending.mayLeave(context)) return;
    if (!mounted) return;
    final info = unwrapInfo(box);
    final keep = await showUnwrapDialog(context, info);
    if (keep == null || !mounted) return;
    final ids = [for (final p in info.pieces) if (p.id != null) p.id!];
    await _step('unwrap ${box.code}', () => _service.unwrapNode(box.id!, keepRule: keep), selectIds: () => ids);
  }

  /// Changes Table [n] to inline forms or back after a confirmation that
  /// names what goes (DS4.17, FD43 A); the selection follows the code.
  Future<void> _changeKind(AppConfigNode n, String kind, KindChangeInfo change) async {
    final words = kind == 'FormRef' ? 'inline forms' : 'a table';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Change ${n.label} to $words?'),
        content: SizedBox(
          width: 440,
          child: testId(
            'designer.kindChange',
            Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (change.removes.isEmpty)
                const Text('Nothing is removed.')
              else ...[
                const Text('These go with the change:'),
                const SizedBox(height: 4),
                for (final r in change.removes) Text('• $r', style: const TextStyle(fontSize: 12)),
              ],
              for (final w in change.warnings)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(w, style: TextStyle(fontSize: 12, color: Colors.orange.shade900)),
                ),
              const SizedBox(height: 8),
              const Text('The code, the place, the rules, the link and the row form stay; Undo brings everything back.',
                  style: TextStyle(fontSize: 12)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          testIdButton('designer.kindChange.ok', () => Navigator.pop(context, true), 'Change'),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final owner = _place?.owner;
    int? newId;
    await _step('change ${n.label} to ${kind == 'FormRef' ? 'inline forms' : 'table'}', () async {
      final tree = await _service.changeKind(n.id!, kind);
      if (owner != null) newId = _findId(tree, n.label, owner.id);
      return tree;
    }, selectId: () => newId);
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
    if (designer) {
      _refreshIssues();
    } else {
      // back in the tree mode the tree takes the keyboard (FD91 A); the
      // designer's canvas takes it itself when it appears
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) takeKeyboardUnlessTyping(_focusNode);
      });
    }
  }

  /// Moves the dragged piece [id] onto the row at [key] (drag and drop in
  /// the tree, formDesigner.md DS2, DS4.2): into a node that holds pieces
  /// (at the end), else before the piece of that row.
  Future<void> _dropOnRow(int id, String key) async {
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
    // into a node that holds pieces (a slot, a Box …) at the end
    final into = target.holds(target.node) ? (parentId: target.node.id!, slot: null as String?) : null;
    if (into != null) {
      if (!await _askBeforeStep(nodeIds: [id], parentId: into.parentId, slot: into.slot, action: 'Move')) return;
      _step('move $code into ${target.node.label}',
          () => _service.moveNodes([id], parentId: into.parentId, slot: into.slot, position: null));
      return;
    }
    final c = target.container;
    if (!target.isPiece || c == null || c.id == null) return;
    var position = target.index;
    if (identical(source.container, c) && source.index < position) position--;
    if (identical(source.container, c) && source.index == position) return;
    final parent = c.id!;
    if (!identical(source.container, c) && !await _askBeforeStep(nodeIds: [id], parentId: parent, action: 'Move')) return;
    _step('move $code', () => _service.moveNode(id, parentId: parent, position: position));
  }

  /// The editor's command keys, in the tree and on the canvas: Alt+arrows
  /// move (P130 A), Ctrl+Z / Ctrl+Shift+Z (Ctrl+Y) undo and redo, Del
  /// deletes, Ctrl+D duplicates, F2 renames (formDesigner.md DS4.14).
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
        if (_several) {
          _moveSeveral(direction);
        } else if (_canMove(direction)) {
          _move(direction);
        }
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
    if (ctrl && event.logicalKey == LogicalKeyboardKey.keyG) {
      // Wrap in Group (DS4.3)
      if (_editable && _selectedBoxes.isNotEmpty) _wrap('Group');
      return KeyEventResult.handled;
    }
    if (ctrl && event.logicalKey == LogicalKeyboardKey.keyC) {
      _copy();
      return KeyEventResult.handled;
    }
    if (ctrl && event.logicalKey == LogicalKeyboardKey.keyV) {
      _paste();
      return KeyEventResult.handled;
    }
    if (ctrl && event.logicalKey == LogicalKeyboardKey.keyD) {
      _duplicateAction?.call();
      return KeyEventResult.handled;
    }
    if (!ctrl && !keyboard.isAltPressed && event.logicalKey == LogicalKeyboardKey.f2) {
      _renameAction?.call();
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
          onDuplicate: _duplicateAction,
          duplicateGreyed: _duplicateGreyed,
          onRename: _renameAction,
          onUndo: _historyAction(true),
          onRedo: _historyAction(false),
          onRestore: _conflict || _sessionInfo.copyTakenAt == null ? null : _restoreAll,
          session: _sessionInfo,
          lastStep: _service.lastStep,
          undoTip: _historyTip(true),
          redoTip: _historyTip(false),
        ),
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
      final several = _selectedBoxes;
      detailPanel = several.length > 1
          ? _batchPanel(several)
          : _panelFor(_selectedKey, place?.node, stale: false, keySuffix: _root?.configVersion, reselect: true);
    } else {
      detailPanel = _panelFor(_detailKey, _detailNode, stale: _detailKey != _selectedKey);
    }
    final editorPanel = AbsorbPointer(
      absorbing: _conflict,
      child: Opacity(opacity: _conflict ? 0.5 : 1, child: detailPanel),
    );

    // Focus scoped to the tree panel only – so _onKey is never in the ancestor
    // chain when a TextField inside the detail panel has focus.
    final focusedTree = NoBrowserMenu(
      child: Focus(
        focusNode: _focusNode,
        onKeyEvent: _onKey,
        child: treePanel,
      ),
    );

    final Widget right = designerForm != null
        ? AbsorbPointer(
            absorbing: _conflict,
            child: Opacity(
              opacity: _conflict ? 0.5 : 1,
              child: NoBrowserMenu(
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
                step: (name, run, {selectCode, selectCodes}) {
                  int? newId;
                  var newIds = <int>[];
                  final owner = designerForm.id!;
                  return _step(name, () async {
                    final tree = await run();
                    if (selectCode != null) newId = _findId(tree, selectCode, owner);
                    if (selectCodes != null) {
                      newIds = [for (final c in selectCodes) _findId(tree, c, owner)].whereType<int>().toList();
                    }
                    return tree;
                  }, selectId: selectCode == null ? null : () => newId, selectIds: selectCodes == null ? null : () => newIds);
                },
                mayLeave: () => _pending.mayLeave(context),
                onOpenNode: (id) => _selectGuarded(id),
                onOpenMenu: _openMenu,
                onDuplicateForPlace: _editable ? (use) => _duplicateForPlace(designerForm.label, use) : null,
                onOpenForm: _openForm,
                onUseForAdd: _editable ? (list) => _useForAdd(designerForm.label, list) : null,
                onFormMenu: (at) => showPieceMenu(context, at, [_newWizardEntry(designerForm)]),
                // copy and paste (DS4.12, D4b)
                clipboardCount: _clipboard?.boxes.length,
                pasteGreyedAt: _pasteGreyedAt,
                onPasteAt: _editable ? (slot, index) => _pasteAt(slot, index) : null,
                pasteRefusal: _pasteRefusal,
                pleaseCheck: _checksOf(designerForm.label, _modelOf(designerForm.id)),
                onCloseCheck: (code) => _closeCheck(designerForm.label, code),
                askBeforeStep: ({nodeIds, bindings, required parentId, slot, required action}) =>
                    _askBeforeStep(nodeIds: nodeIds, bindings: bindings, parentId: parentId, slot: slot, action: action),
                onMenu: _pieceMenu,
                onKey: _commandKey,
                openPages: _openPages,
                onOpenPage: _openPage,
                selectedIds: _selectedIds.toSet(),
                onSelectMore: _selectMore,
                onClearSelection: _clearSelection,
                selectionBar: _selectionBar(),
                ),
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
      isSelected: vn.key == _selectedKey || (vn.node.id != null && _multi.length > 1 && _multi.contains(vn.node.id) && vn.node.isInstance),
      isExpanded: _expandedKeys.contains(vn.key),
      hasChildren: vn.node.children.isNotEmpty,
      isMatch: matchKeySet.contains(vn.key),
      onTap: () async {
        final keyboard = HardwareKeyboard.instance;
        final more = keyboard.isControlPressed || keyboard.isMetaPressed;
        if (designer && vn.node.id != null && (more || keyboard.isShiftPressed)) {
          // Ctrl / Shift in the tree (DS4.13; a piece on another page: a plain click, FD80 B)
          await _selectMore(vn.node.id!, range: !more);
          _focusNode.requestFocus();
          return;
        }
        if (designer && vn.key != _selectedKey && !await _pending.mayLeave(context)) return;
        if (!mounted) return;
        setState(() {
          _selectedKey = vn.key;
          _multi.clear();
          _anchor = vn.node.id;
        });
        _focusNode.requestFocus();
      },
      onDoubleTap: () {
        setState(() => _selectedKey = vn.key);
        _showDetailGuarded(vn.key, vn.node);
        // Do not re-focus the tree – the detail panel needs focus next.
      },
      onSecondaryTap: vn.node.id == null || _kinds?.isPiece(vn.node.typeCode) != true
          ? null
          : (at) => _pieceMenu(vn.node.id!, at),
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
        choices: (r) => _service.fetchChoices(r, ownerId: node.owner.id),
        askRule: ({required int containerId, String? expressionRef, String? path, required bool not}) => _askBeforeStep(
            containerId: containerId, expressionRef: expressionRef, path: path, not: not, action: 'Save'),
        afterRuleSaved: (id) => _tidyUp(id),
        extra: node.owner.form ? _layoutSection(node.owner.id, node.id) : null,
        // D4b: a FormRef's form and link, a Wizard's after Finish with grey lines; the limit question
        choiceList: node.owner.form
            ? (kind, property) => _service.fetchChoiceList(kind, property, formId: node.owner.id, pieceId: node.id)
            : null,
        askLimit: node.owner.form ? ({required int formRefId, int? min, int? max}) => _askLimit(node, formRefId, min, max) : null,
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
      extra: owner != null && owner.form && node?.typeCode == 'DataFormElement'
          ? _layoutSection(owner.id, node?.id)
          : node?.typeCode == 'DataForm' && node?.id != null && node!.formTree != null
              // a tree form's panel: "New wizard from this form" (DS4.22, D4b)
              ? Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: testId(
                    'designer.form.newWizard',
                    OutlinedButton.icon(
                      onPressed: _editable && !node.formIsWizard ? () => _newWizard(node) : null,
                      icon: const Icon(Icons.auto_fix_high, size: 16),
                      label: const Text('New wizard from this form'),
                    ),
                  ),
                )
              : null,
      // a select's list with hints and "Create list …" (DS4.9, FD87 D; D4b)
      choiceList: owner != null && owner.form && node?.typeCode == 'DataFormElement' && node?.id != null
          ? (property) => _service.fetchChoiceList('DataFormElement', property, formId: owner.id, pieceId: node!.id)
          : null,
      onCreateList: owner != null && owner.form && node?.typeCode == 'DataFormElement' && node?.id != null && _editable
          ? () async {
              await _step('', () => _service.createListFor(node!.id!));
            }
          : null,
    );
  }

  /// Opens page [page] of bar [bar] (DS3.10).
  void _openPage(String bar, String page) {
    if (_openPages[bar] == page) return;
    final form = _modelOf(_place?.owner?.id);
    setState(() {
      _openPages[bar] = page;
      // a page change ends a multi-selection (FD80 B): when a selected
      // piece stands on another page of this bar (following the selection
      // onto its own page keeps it)
      if (form == null || _multi.any((id) => (pagesShowing(form, id)[bar] ?? page) != page)) _multi.clear();
    });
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
