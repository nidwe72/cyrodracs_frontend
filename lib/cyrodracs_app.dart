import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bootstrap5/flutter_bootstrap5.dart';
import 'home_page.dart';
import 'theme/app_theme.dart';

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

/// The root widget of a cyrodracs web app: theme and [HomePage].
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
          theme: bs.toTheme(
            theme: ThemeData(
              appBarTheme: AppBarTheme(
                backgroundColor: bs.colors.dark,
                foregroundColor: bs.colors.white,
                elevation: 0,
              ),
              tabBarTheme: TabBarThemeData(
                labelColor: bs.colors.primary,
                unselectedLabelColor: bs.colors.secondary,
                indicatorColor: bs.colors.primary,
              ),
              elevatedButtonTheme: ElevatedButtonThemeData(
                style: ElevatedButton.styleFrom(
                  backgroundColor: bs.colors.primary,
                  foregroundColor: bs.colors.white,
                  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
                ),
              ),
              outlinedButtonTheme: OutlinedButtonThemeData(
                style: OutlinedButton.styleFrom(
                  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
                ),
              ),
              textButtonTheme: TextButtonThemeData(
                style: TextButton.styleFrom(
                  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
                ),
              ),
              inputDecorationTheme: InputDecorationTheme(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: bs.colors.secondary),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: bs.colors.black50, width: 2),
                ),
                floatingLabelStyle: const TextStyle(color: Colors.black),
                floatingLabelBehavior: FloatingLabelBehavior.always,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              cardTheme: CardThemeData(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.zero,
                  side: BorderSide(color: Colors.grey.shade200),
                ),
                elevation: 0,
                margin: EdgeInsets.zero,
              ),
              dialogTheme: const DialogThemeData(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
              ),
              dataTableTheme: DataTableThemeData(
                headingRowColor: WidgetStateProperty.all(Colors.grey.shade100),
                headingTextStyle: AppTheme.tableHeaderStyle,
                dataTextStyle: const TextStyle(fontSize: 13),
                columnSpacing: AppTheme.spacingLg,
                horizontalMargin: AppTheme.spacingMd,
              ),
            ),
          ),
          home: HomePage(fallbackName: fallbackName),
        );
      },
    );
  }
}
