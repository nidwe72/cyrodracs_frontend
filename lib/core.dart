/// The core of the cyrodracs widget library (widgetLibrary.md WG3): models,
/// descriptions, the form controller, the event tree, actions, list
/// sources, design tokens. Pure Dart, no Flutter.
///
/// **Experimental until 1.0**: the API may still change in a minor
/// release.
///
/// Two of its names are also Flutter names: [Text] (a translatable text)
/// and [ValueChanged] (the event of a changed value). Import this library
/// with a prefix next to Flutter:
///
/// ```dart
/// import 'package:flutter/material.dart';
/// import 'package:cyrodracs_frontend/core.dart' as core;
///
/// final label = core.Text.literal('Name');
/// ```
///
/// The widgets that work on the core are in `widgets.dart`.
library cyrodracs_core;

export 'core/action.dart';
export 'core/config_forms.dart';
export 'core/configured_forms.dart';
export 'core/debouncer.dart';
export 'core/description.dart';
export 'core/display.dart';
export 'core/events.dart';
export 'core/form_controller.dart';
export 'core/form_data_source.dart';
export 'core/grid_placement.dart';
export 'core/like_pattern.dart';
export 'core/list_model.dart';
export 'core/list_source.dart';
export 'core/models/app_config_node.dart';
export 'core/models/column_filter_meta.dart';
export 'core/models/data_form.dart';
export 'core/models/data_form_element.dart';
export 'core/models/editor_stack.dart';
export 'core/models/flat_tree.dart';
export 'core/models/form_values.dart';
export 'core/notifier.dart';
export 'core/reactions.dart';
export 'core/record_model.dart';
export 'core/rendered.dart';
export 'core/text.dart';
export 'core/tokens.dart';
export 'core/transport.dart';
export 'core/value_model.dart';
