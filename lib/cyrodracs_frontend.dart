/// cyrodracs_frontend: the web frontend of the cyrodracs framework as a
/// Flutter library. An application (for example photracs_frontend) depends
/// on it and starts it from its own `main()`:
///
/// ```dart
/// import 'package:cyrodracs_frontend/cyrodracs_frontend.dart';
///
/// void main() => runCyrodracsApp(fallbackName: 'myapp');
/// ```
///
/// Build defines read by the library: `BACKEND_URL` (GraphQL address) and
/// `E2E` (semantics tree for the UI tests).
///
/// An application may register its own widgets for element types at start
/// (`runCyrodracsApp(widgets: WidgetRegistry(…))`, experimental until 1.0)
/// and its own screens for the App tab's menu
/// (`runCyrodracsApp(pages: [AppPage(…)])`, experimental until 1.0);
/// the widgets, the core and the renderer are the libraries `widgets.dart`
/// and `core.dart`, both experimental until 1.0.
library cyrodracs_frontend;

export 'app_page.dart' show AppPage;
export 'cyrodracs_app.dart' show CyrodracsApp, runCyrodracsApp;
export 'widgets/widget_registry.dart'
    show ElementWidgetBuilder, ElementWidgetRequest, WidgetRegistry, WidgetRegistryScope;
