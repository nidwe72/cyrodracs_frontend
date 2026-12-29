import 'package:flutter/widgets.dart';

/// A screen of the application in the App tab's menu, below the views of
/// the configuration (phase 1b-7; experimental until 1.0): a menu entry
/// with [label] (test ID `menu.<code>`) that shows what [builder] builds,
/// under the stack path like a configured view. The demo's renderer
/// playground is one.
///
/// ```dart
/// void main() => runCyrodracsApp(fallbackName: 'demo', pages: [
///       AppPage(code: 'rendererPlayground', label: 'Renderer playground',
///           builder: (context) => const RendererPlayground()),
///     ]);
/// ```
class AppPage {
  /// A page [code] shown as [label] in the menu, built by [builder].
  const AppPage({required this.code, required this.label, required this.builder});

  /// The page's code: unique beside the configured views' codes; its menu
  /// entry's test ID is `menu.<code>`.
  final String code;

  /// The menu entry's text and the stack path's first step.
  final String label;

  /// Builds the page.
  final WidgetBuilder builder;
}
