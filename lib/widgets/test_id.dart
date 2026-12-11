import 'package:flutter/widgets.dart';

/// Attaches a stable test ID for the UI tests (`testing.md` T4).
///
/// With semantics switched on (`--dart-define=E2E=true`), Flutter web
/// writes the ID as the HTML attribute `flt-semantics-identifier`, which
/// the tests use as their test-ID attribute. Without semantics it costs
/// nothing. `container: true` keeps the node from being merged into its
/// parent; `explicitChildNodes: true` keeps descendants (e.g. a dropdown's
/// button semantics) from annotating this node, which would also lose the
/// ID. IDs are built from configuration codes; the scheme is in
/// `testing.md` T4.2.
Widget testId(String id, Widget child) => Semantics(
      identifier: id,
      container: true,
      explicitChildNodes: true,
      child: child,
    );
