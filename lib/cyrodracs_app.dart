import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bootstrap5/flutter_bootstrap5.dart';
import 'home_page.dart';
import 'core/tokens.dart';
import 'theme/token_theme.dart';

/// UI-test build (`--dart-define=E2E=true`): build the semantics tree from
/// the start, so test IDs are in the page (`testing.md` T4.1). A define is
/// read when the application is built, so it reaches this library too.
const _e2e = bool.fromEnvironment('E2E');

/// Starts a cyrodracs web app. An application's `main()` calls this with its
/// own name; [fallbackName] is shown until the backend answers with the
/// configured name (query `appInfo`), and when it cannot be reached.
/// The backend address is the build define `BACKEND_URL` (`backend_url.dart`).
void runCyrodracsApp({required String fallbackName}) {
  WidgetsFlutterBinding.ensureInitialized();
  if (_e2e) SemanticsBinding.instance.ensureSemantics();
  runApp(CyrodracsApp(fallbackName: fallbackName));
}

/// The root widget of a cyrodracs web app: theme and [HomePage]. The theme
/// is the standard design tokens mapped to ThemeData (widgetLibrary.md WG9.3).
class CyrodracsApp extends StatelessWidget {
  const CyrodracsApp({super.key, required this.fallbackName});

  /// The application's name until the backend's name is loaded.
  final String fallbackName;

  @override
  Widget build(BuildContext context) {
    return FlutterBootstrap5(
      builder: (ctx) {
        final bs = BootstrapTheme.of(ctx);
        return MaterialApp(
          title: fallbackName,
          theme: tokenThemeData(DesignTokens.standard, bs),
          home: HomePage(fallbackName: fallbackName),
        );
      },
    );
  }
}
