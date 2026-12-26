// Config forms in code (widgetLibrary.md WG6): the config editor's node
// types assembled as form descriptions and drawn by the same renderer as
// app forms, through a ConfigNodeDataSource. Nothing is stored, so the
// editor works even when the configuration is broken. Codes have no dot
// and the reserved prefix `cyConfig_` (the checker warns about an app form
// with it, RESERVED_PREFIX), so they fit the dotted test IDs
// (`field.cyConfig_sortField.direction`).
//
// The 0.6.0 proof (phase WB5b) is the sort field of an entity provider:
// its direction is a list that exists today (the built-in list
// `cy:enumValues:SortDirection`, asked by name through the generic list
// query). The other node types keep the hand-built panel until later runs
// move them here one by one.

import 'description.dart';
import 'models/data_form_element.dart';

/// The coded config forms, by the config node type they edit.
abstract final class ConfigForms {
  /// The prefix of every coded form's code.
  static const prefix = 'cyConfig_';

  /// An entity provider's sort field: its code, the attribute path it
  /// sorts by (a text with completions of the provider's entity) and the
  /// direction (ASC or DESC, never empty).
  static final sortField = FormDescription(
    '${prefix}sortField',
    // The record the form edits: a config node of this type
    entityValue: 'SortField',
    elements: [
      ElementDescription(key: 'code', label: 'Code', type: DataFormElementType.inputString, editable: true),
      ElementDescription(
        key: 'field',
        label: 'Field (dot-path)',
        type: DataFormElementType.inputString,
        widget: textWithCompletions,
        editable: true,
      ),
      ElementDescription(
        key: 'direction',
        label: 'Direction',
        type: DataFormElementType.select,
        entityProviderRef: 'cy:enumValues:SortDirection',
        renderer: 'code',
        editable: true,
        noneOption: false,
      ),
    ],
  );

  /// The code-only widget "text with completions" (WG8.2: drawn from
  /// code, never a stored element type).
  static const textWithCompletions = 'textWithCompletions';

  /// Every coded form, by node type code.
  static final Map<String, FormDescription> byNodeType = {'SortField': sortField};

  /// The coded form of config node type [typeCode]; null while the type
  /// keeps the hand-built panel.
  static FormDescription? forNodeType(String? typeCode) => byNodeType[typeCode];
}
