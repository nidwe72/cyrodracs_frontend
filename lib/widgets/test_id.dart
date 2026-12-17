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
///
/// [keyed] gives the node the key `ValueKey(id)`. Use it for siblings that
/// come and go in one Row (the table header buttons "+", clear filters,
/// reload): without a key Flutter reuses the element of one button for
/// another when a sibling appears, and the reused semantics node keeps its
/// old ID in the browser, because Flutter (3.41) does not count a changed
/// `identifier` as a semantics change and sends no update for it. The
/// form's versions table showed "add" twice and no "clearFilters" (lens
/// model update review fixes, 2026-12-17).
Widget testId(String id, Widget child, {bool keyed = false}) => Semantics(
      key: keyed ? ValueKey('testId:$id') : null,
      identifier: id,
      container: true,
      explicitChildNodes: true,
      child: child,
    );
