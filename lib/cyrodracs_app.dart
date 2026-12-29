import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bootstrap5/flutter_bootstrap5.dart';
import 'app_page.dart';
import 'home_page.dart';
import 'core/tokens.dart';
import 'theme/token_theme.dart';
import 'widgets/widget_registry.dart';

/// UI-test build (`--dart-define=E2E=true`): build the semantics tree from
/// the start, so test IDs are in the page (`testing.md` T4.1). A define is
/// read when the application is built, so it reaches this library too.
const _e2e = bool.fromEnvironment('E2E');

/// Starts a cyrodracs web app. An application's `main()` calls this with its
/// own name; [fallbackName] is shown until the backend answers with the
/// configured name (query `appInfo`), and when it cannot be reached.
/// The backend address is the build define `BACKEND_URL` (`backend_url.dart`).
///
/// [widgets] is the application's widget registry (widgetLibrary.md
/// WG12.2, experimental until 1.0): the framework's built-in widgets plus
/// the application's overrides; none = [WidgetRegistry.standard].
///
/// [pages] are the application's own screens in the App tab's menu, below
/// the configured views ([AppPage], experimental until 1.0).
void runCyrodracsApp({required String fallbackName, WidgetRegistry? widgets, List<AppPage> pages = const []}) {
  WidgetsFlutterBinding.ensureInitialized();
  if (_e2e) SemanticsBinding.instance.ensureSemantics();
  runApp(CyrodracsApp(fallbackName: fallbackName, widgets: widgets, pages: pages));
}

/// The root widget of a cyrodracs web app: theme and [HomePage]. The theme
/// is the standard design tokens mapped to ThemeData (widgetLibrary.md WG9.3).
class CyrodracsApp extends StatelessWidget {
  /// Creates the app; [fallbackName] as in [runCyrodracsApp].
  const CyrodracsApp({super.key, required this.fallbackName, this.widgets, this.pages = const []});

  /// The application's name until the backend's name is loaded.
  final String fallbackName;

  /// The application's widget registry; null = [WidgetRegistry.standard].
  final WidgetRegistry? widgets;

  /// The application's own screens in the App tab's menu ([AppPage]).
  final List<AppPage> pages;

  @override
  Widget build(BuildContext context) {
    return WidgetRegistryScope(
      registry: widgets ?? WidgetRegistry.standard,
      child: FlutterBootstrap5(
      builder: (ctx) {
        final bs = BootstrapTheme.of(ctx);
        return MaterialApp(
          title: fallbackName,
          theme: tokenThemeData(DesignTokens.standard, bs),
          home: HomePage(fallbackName: fallbackName, pages: pages),
        );
      },
    ));
  }
}
