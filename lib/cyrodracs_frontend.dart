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
library;

export 'cyrodracs_app.dart' show CyrodracsApp, runCyrodracsApp;
