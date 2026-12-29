/// The widgets of the cyrodracs widget library (widgetLibrary.md WG8):
/// field widgets on value models, display widgets, the action button, the
/// form renderer with its data source and the design tokens' theme
/// binding. The widget registry is in `cyrodracs_frontend.dart`, next to
/// `runCyrodracsApp`.
///
/// **Experimental until 1.0**: the API may still change in a minor
/// release.
///
/// The widgets take the core's models and texts (`core.dart`, pure Dart).
/// Import the core with a prefix: two of its names, `Text` and
/// `ValueChanged`, are also Flutter names:
///
/// ```dart
/// import 'package:flutter/material.dart';
/// import 'package:cyrodracs_frontend/widgets.dart';
/// import 'package:cyrodracs_frontend/core.dart' as core;
///
/// Widget badge(core.ValueModel<Object?> model) => BadgeWidget(
///     model: model, tone: core.DisplayTone.success, label: core.Text.literal('State'));
/// ```
library cyrodracs_widgets;

// The renderer and its bindings (WG2)
export 'basic/entity_form_data_source.dart';
export 'basic/form_renderer_view.dart';
export 'basic/provider_list_query.dart';
export 'basic/render_query.dart';

// Theme binding of the design tokens (WG9.3)
export 'theme/field_colors.dart';
export 'theme/token_theme.dart';

// Widgets
export 'widgets/action_button.dart';
export 'widgets/core_node_scope.dart';
export 'widgets/test_id.dart';
export 'widgets/display/alert_widget.dart';
export 'widgets/display/badge_widget.dart';
export 'widgets/display/card_widget.dart';
export 'widgets/display/chip_widget.dart';
export 'widgets/display/display_widget.dart';
export 'widgets/display/status_dot_widget.dart';
export 'widgets/fields/checkbox_field.dart';
export 'widgets/fields/checkbox_group_field.dart';
export 'widgets/fields/completion_text_field.dart';
export 'widgets/fields/date_field.dart';
export 'widgets/fields/date_range_field.dart';
export 'widgets/fields/date_time_field.dart';
export 'widgets/fields/field_format.dart';
export 'widgets/fields/field_ids.dart';
export 'widgets/fields/field_message.dart';
export 'widgets/fields/field_model.dart';
export 'widgets/fields/locked_value.dart';
export 'widgets/fields/multi_select_field.dart';
export 'widgets/fields/number_field.dart';
export 'widgets/fields/password_field.dart';
export 'widgets/fields/picker_text_field.dart';
export 'widgets/fields/radio_group_field.dart';
export 'widgets/fields/rating_field.dart';
export 'widgets/fields/searchable_select_field.dart';
export 'widgets/fields/select_field.dart';
export 'widgets/fields/slider_field.dart';
export 'widgets/fields/text_input_field.dart';
export 'widgets/fields/time_field.dart';
export 'widgets/fields/toggle_field.dart';
export 'widgets/fields/year_month_field.dart';
export 'widgets/fields/year_picker_field.dart';

// Rendered values: the server's render service drawn (renderables.md RN8)
export 'widgets/rendered/rendered_text.dart';
export 'widgets/rendered/rendered_view.dart';

// The candidate fetcher of the searchable select (its file is the column
// filter's, not exported otherwise)
export 'widgets/filters/entity_ref_filter_input.dart' show CandidatePageFetcher;
