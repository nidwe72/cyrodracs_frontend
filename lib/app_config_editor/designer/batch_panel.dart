// The panel of a multi-selection (formDesigner.md DS4.13; FD44 A, FD55 A;
// phase D3b): Editable and Mandatory on every selected piece, each a
// tri-state box ("mixed" while the pieces differ), saved together with its
// own Save as one step (`setConfigNodesValues`). A property a selected piece
// does not have is greyed with the reason (the server refuses the whole step
// the same way). Leaving with unsaved changes asks Save / Discard / Stay
// (the editor's [PendingEdits]).

import 'package:flutter/material.dart';

import '../../widgets/test_id.dart';
import '../app_config_service.dart';
import '../config_kinds.dart';
import '../pending_edits.dart';
import 'designer_model.dart';

class BatchPanel extends StatefulWidget {
  const BatchPanel({super.key, required this.boxes, required this.pending, required this.save});

  /// The selected pieces, in tree order.
  final List<DesignerBox> boxes;
  final PendingEdits pending;

  /// Saves [values] on all pieces as the step [name]; true when saved.
  final Future<bool> Function(String name, List<ChildValueInput> values) save;

  @override
  State<BatchPanel> createState() => _BatchPanelState();
}

/// What a tri-state box shows for [values]: true, false, or null ("mixed").
bool? mixedOf(Iterable<bool> values) {
  if (values.every((v) => v)) return true;
  if (values.every((v) => !v)) return false;
  return null;
}

class _BatchPanelState extends State<BatchPanel> {
  /// The values changed and not saved (property name → value).
  final Map<String, bool> _changed = {};

  List<DesignerBox> get _boxes => widget.boxes;

  @override
  void initState() {
    super.initState();
    widget.pending.attach(this, piece: '${_boxes.length} pieces', count: () => _changed.length, save: _save);
  }

  @override
  void dispose() {
    widget.pending.detach(this);
    super.dispose();
  }

  /// Why [property] cannot be set on all pieces; null: it can.
  String? _greyed(String property) {
    for (final b in _boxes) {
      final has = property == 'mandatory' ? b.isInput : (b.isInput || b.isTable || b.isFormRef);
      if (!has) return "'${b.code}' is ${kindLabel(b.kind) == 'Input' ? 'an' : 'a'} ${kindLabel(b.kind)}: it has no $property";
    }
    return null;
  }

  bool? _stored(String property) =>
      mixedOf([for (final b in _boxes) property == 'mandatory' ? b.mandatory : b.editable]);

  Future<bool> _save() async {
    if (_changed.isEmpty) return true;
    final words = [
      for (final e in _changed.entries) '${e.key[0].toUpperCase()}${e.key.substring(1)}${e.value ? '' : ' off'}',
    ].join(' and ');
    final ok = await widget.save('$words on ${_boxes.length} pieces', [
      for (final e in _changed.entries) ChildValueInput.text(e.key, '${e.value}'),
    ]);
    if (ok && mounted) setState(_changed.clear);
    widget.pending.changed();
    return ok;
  }

  Widget _box(String property, String label) {
    final greyed = _greyed(property);
    final value = _changed.containsKey(property) ? _changed[property] : _stored(property);
    return testId(
      'designer.batch.$property',
      CheckboxListTile(
        dense: true,
        tristate: true,
        value: value,
        title: Text(label),
        subtitle: greyed != null
            ? Text(greyed, style: TextStyle(fontSize: 11, color: Colors.grey.shade600))
            : (value == null ? const Text('mixed', style: TextStyle(fontSize: 11)) : null),
        controlAffinity: ListTileControlAffinity.leading,
        onChanged: greyed != null
            ? null
            : (v) {
                // a click on "mixed" sets it on all
                setState(() => _changed[property] = v ?? !(value ?? false));
                widget.pending.changed();
              },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return testId(
      'designer.batchPanel',
      ListView(padding: const EdgeInsets.all(12), children: [
        Text('${_boxes.length} pieces selected', style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(_boxes.map((b) => b.code).join(', '), style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
        const SizedBox(height: 8),
        _box('editable', 'Editable'),
        _box('mandatory', 'Mandatory'),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: testId(
            'designer.batch.save',
            FilledButton(onPressed: _changed.isEmpty ? null : _save, child: const Text('Save')),
          ),
        ),
      ]),
    );
  }
}
