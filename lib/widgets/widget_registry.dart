// The widget registry (widgetLibrary.md WG12.2, phase WB8): a lookup
// "element kind → widget builder" and "renderer name → display renderer"
// that the form renderer asks before it draws an element. The framework
// fills it with its built-ins; an application passes its own entries to
// `runCyrodracsApp(widgets: …)` at start, which override or add to them.
//
// Experimental until 1.0: the API may still change in a minor release.

import 'package:flutter/widgets.dart';

import '../core/description.dart';
import '../core/display.dart';
import '../core/models/data_form_element.dart';
import '../core/text.dart' as core;
import '../core/value_model.dart';
import 'display/alert_widget.dart';
import 'display/badge_widget.dart';
import 'display/card_widget.dart';
import 'display/chip_widget.dart';
import 'display/status_dot_widget.dart';

/// What a widget builder gets for one element of a form.
class ElementWidgetRequest {
  /// Creates the request for [element] of the form [formCode].
  const ElementWidgetRequest({
    required this.context,
    required this.element,
    required this.formCode,
    required this.model,
    required this.label,
    required this.testIdBase,
    required this.renderer,
  });

  /// Where the widget is built (theme, scopes).
  final BuildContext context;

  /// The element's description (type, label, options, tone, …).
  final ElementDescription element;

  /// The code of the form the element belongs to.
  final String formCode;

  /// The element's value: reads the record's value; writing it changes the
  /// record as a user's edit does (display elements ignore writes).
  final ValueModel<Object?> model;

  /// The element's label as the field widgets take it (mandatory fields
  /// end with " *").
  final core.Text label;

  /// The element's base test ID (`field.<form>.<element>`); parts are named
  /// from it.
  final String testIdBase;

  /// The display renderer named by the element's `renderer`, else
  /// [plainDisplay].
  final DisplayRenderer renderer;

  /// The element's colour role (display types; neutral when none is set).
  DisplayTone get tone => DisplayTone.parse(element.tone);
}

/// Builds the widget of one element.
typedef ElementWidgetBuilder = Widget Function(ElementWidgetRequest request);

/// The lookup the form renderer asks before it draws an element: element
/// kind → widget builder, renderer name → display renderer.
///
/// An element's kind is its description's `widget`, for configured
/// elements the name of its type (`badge`, `inputString`). The registry
/// starts from the framework's built-ins ([standard]: the display types
/// `alert`, `badge`, `chip`, `card`, `statusDot`; the renderer `plain`);
/// the entries an application passes override or add to them.
///
/// What an application may register in this version:
/// * a builder for a configurable element type (a name of
///   [DataFormElementType], except `grid`), drawn in place of the built-in
///   widget wherever the element is shown editable (and always for a
///   display type); locked, context-bound, unknown and broken elements
///   stay as the renderer draws them;
/// * display renderers under any name; a display element whose `renderer`
///   names one is drawn with it.
///
/// Other kinds throw an [ArgumentError]: new element types need the
/// backend's enum, and the prefix `app:` is reserved for application
/// kinds of a later version.
///
/// Experimental until 1.0.
class WidgetRegistry {
  /// The framework's built-ins plus the application's [elements] and
  /// [renderers], which override built-ins of the same name.
  WidgetRegistry({
    Map<String, ElementWidgetBuilder> elements = const {},
    Map<String, DisplayRenderer> renderers = const {},
  })  : _elements = {..._builtInElements, ..._checkedElements(elements)},
        _renderers = {..._builtInRenderers, ...renderers};

  WidgetRegistry._standard()
      : _elements = _builtInElements,
        _renderers = _builtInRenderers;

  /// The framework's built-ins only.
  static final WidgetRegistry standard = WidgetRegistry._standard();

  /// The reserved prefix of application kinds (a later version).
  static const reservedAppPrefix = 'app:';

  /// The name of the built-in renderer [plainDisplay].
  static const plainRenderer = 'plain';

  final Map<String, ElementWidgetBuilder> _elements;
  final Map<String, DisplayRenderer> _renderers;

  /// The builder of [kind], or null when the renderer draws it itself.
  ElementWidgetBuilder? elementBuilder(String kind) => _elements[kind];

  /// The display renderer called [name], or null.
  DisplayRenderer? renderer(String name) => _renderers[name];

  /// The element kinds that have a builder.
  Iterable<String> get elementKinds => _elements.keys;

  /// The names of the display renderers.
  Iterable<String> get rendererNames => _renderers.keys;

  /// The registry of the nearest [WidgetRegistryScope], else [standard].
  static WidgetRegistry of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WidgetRegistryScope>()?.registry ?? standard;

  static Map<String, ElementWidgetBuilder> _checkedElements(Map<String, ElementWidgetBuilder> elements) {
    for (final kind in elements.keys) {
      if (kind.startsWith(reservedAppPrefix)) {
        throw ArgumentError.value(kind, 'elements',
            "the prefix '$reservedAppPrefix' is reserved for application kinds of a later version");
      }
      final type = parseElementType(kind);
      if (type == null || type.name != kind) {
        throw ArgumentError.value(kind, 'elements', 'not an element type of this library');
      }
      if (type == DataFormElementType.grid) {
        throw ArgumentError.value(kind, 'elements', 'the grid is drawn by the renderer itself');
      }
    }
    return elements;
  }

  static final Map<String, ElementWidgetBuilder> _builtInElements = {
    for (final t in displayElementTypes) t.name: _displayWidget,
  };

  static const Map<String, DisplayRenderer> _builtInRenderers = {plainRenderer: plainDisplay};
}

/// The built-in display widgets (WG8.1).
Widget _displayWidget(ElementWidgetRequest r) {
  final e = r.element;
  final (model, renderer, tone, label, base) = (r.model, r.renderer, r.tone, core.Text.literal(e.label), r.testIdBase);
  return switch (e.type) {
    DataFormElementType.alert => AlertWidget(model: model, renderer: renderer, tone: tone, label: label, testIdBase: base),
    DataFormElementType.badge => BadgeWidget(model: model, renderer: renderer, tone: tone, label: label, testIdBase: base),
    DataFormElementType.chip => ChipWidget(model: model, renderer: renderer, tone: tone, label: label, testIdBase: base),
    DataFormElementType.card => CardWidget(model: model, renderer: renderer, tone: tone, label: label, testIdBase: base),
    DataFormElementType.statusDot => StatusDotWidget(model: model, renderer: renderer, tone: tone, label: label, testIdBase: base),
    _ => const SizedBox.shrink(),
  };
}

/// Makes [registry] the widget registry of everything below it
/// (`runCyrodracsApp` puts one above the app).
class WidgetRegistryScope extends InheritedWidget {
  /// Puts [registry] above [child].
  const WidgetRegistryScope({super.key, required this.registry, required super.child});

  /// The registry the renderer below uses.
  final WidgetRegistry registry;

  @override
  bool updateShouldNotify(WidgetRegistryScope oldWidget) => !identical(registry, oldWidget.registry);
}
