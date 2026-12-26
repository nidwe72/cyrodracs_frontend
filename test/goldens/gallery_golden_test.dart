@Tags(['golden'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:cyrodracs_frontend/core/tokens.dart';
import 'package:cyrodracs_frontend/gallery/widget_gallery.dart';
import 'package:cyrodracs_frontend/theme/token_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bootstrap5/flutter_bootstrap5.dart';
import 'package:flutter_test/flutter_test.dart';

/// Goldens (widgetLibrary.md WG10.4): every gallery entry drawn in the light
/// theme with real fonts and compared with its stored picture
/// `gallery/<test ID>.png`. A display widget's entry is one picture per
/// tone (`gallery.alert.warning`). An intended change updates the pictures
/// in the same commit: `flutter test --update-goldens test/goldens/`.
///
/// The fonts (Roboto, Material Icons, Cousine as "monospace") are bundled
/// in `fonts/` (licences in `fonts/README.md`) and loaded only in this file
/// (each test file runs in its own isolate), so the other tests keep the
/// test font.
void main() {
  setUpAll(() async {
    final dir = '${Directory.current.path}/test/goldens/fonts';
    Future<ByteData> bytes(String file) async =>
        ByteData.sublistView(await File('$dir/$file').readAsBytes());
    final roboto = FontLoader('Roboto');
    for (final f in ['Roboto-Light.ttf', 'Roboto-Regular.ttf', 'Roboto-Italic.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']) {
      roboto.addFont(bytes(f));
    }
    await roboto.load();
    await (FontLoader('MaterialIcons')..addFont(bytes('MaterialIcons-Regular.otf'))).load();
    // The family "monospace" (completions, code) is the browser's
    // monospace font in the web app; here Cousine stands in for it.
    await (FontLoader('monospace')..addFont(bytes('Cousine-Regular.ttf'))).load();
  });

  /// [theme] with the family Roboto on the text styles that have none. The
  /// Bootstrap text theme leaves some styles unset (the buttons'
  /// labelLarge, titleMedium); the web app draws those in its default font
  /// Roboto, a widget test in the test font, whose glyphs are boxes. Only
  /// the family is filled in; the set styles win.
  ThemeData withDefaultFont(ThemeData theme) {
    const r = TextStyle(fontFamily: 'Roboto');
    const families = TextTheme(
      displayLarge: r, displayMedium: r, displaySmall: r,
      headlineLarge: r, headlineMedium: r, headlineSmall: r,
      titleLarge: r, titleMedium: r, titleSmall: r,
      bodyLarge: r, bodyMedium: r, bodySmall: r,
      labelLarge: r, labelMedium: r, labelSmall: r,
    );
    return theme.copyWith(textTheme: families.merge(theme.textTheme));
  }

  /// The gallery's switches and counters, which are no entries.
  const notEntries = {'gallery.readOnly', 'gallery.messages', 'gallery.actionRuns'};
  const tones = ['neutral', 'primary', 'success', 'warning', 'error'];

  /// The test IDs that get a picture: each `gallery.<entry>`, a display
  /// widget's entry replaced by its tones.
  List<String> entryIds(WidgetTester tester) {
    final ids = <String>{
      for (final w in tester.widgetList<Semantics>(find.byType(Semantics)))
        if (w.properties.identifier case final String id when id.startsWith('gallery.')) id,
    };
    return [
      for (final id in ids)
        if (id.split('.').length == 2 && !notEntries.contains(id))
          ...(ids.contains('$id.${tones.first}') ? [for (final t in tones) '$id.$t'] : [id]),
    ];
  }

  testWidgets('every gallery entry matches its golden (light)', (tester) async {
    tester.view.physicalSize = const Size(1400, 6000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: withDefaultFont(tokenThemeData(DesignTokens.standard, ScreenData.fallBack())),
      home: const Scaffold(body: WidgetGallery()),
    ));
    await tester.pumpAndSettle();

    final ids = entryIds(tester);
    expect(ids, hasLength(57), reason: 'a new gallery entry needs its golden: update this count with it');
    final layer = RendererBinding.instance.renderViews.first.debugLayer! as OffsetLayer;
    for (final id in ids) {
      final finder = find.byWidgetPredicate((w) => w is Semantics && w.properties.identifier == id);
      // The floating label of an outlined field is drawn above the
      // field's box, so the picture starts 10 px higher.
      final box = tester.getRect(finder);
      final rect = Rect.fromLTRB(box.left, box.top - 10, box.right, box.bottom + 2);
      expect(rect.bottom, lessThanOrEqualTo(6000), reason: '$id lies inside the view');
      final Future<ui.Image> picture = layer.toImage(rect);
      await expectLater(picture, matchesGoldenFile('gallery/$id.png'), reason: id);
    }
  });
}
