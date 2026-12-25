// Text (widgetLibrary.md WG4.7) and the action model (WG11.1).
import 'dart:async';

import 'package:cyrodracs_frontend/core/action.dart';
import 'package:cyrodracs_frontend/core/text.dart';
import 'package:flutter_test/flutter_test.dart';

class _Upper implements TextResolver {
  @override
  String resolveKey(String key, Map<String, Object?> values) => key.toUpperCase();
}

void main() {
  group('Text', () {
    test('a literal resolves to its words', () {
      expect(const Text.literal('x').resolve(), 'x');
    });

    test('the stub resolver gives the key, values filled in', () {
      expect(const Text.key('app.save').resolve(), 'app.save');
      expect(const Text.key('rows {n} of {total}', {'n': 3, 'total': 40}).resolve(), 'rows 3 of 40');
      expect(const Text.key('{missing}').resolve(), '{missing}');
    });

    test('a composite joins its parts; another resolver is used for keys', () {
      const t = Text.composite([Text.literal('Lens'), Text.key('app.new')], separator: ' · ');
      expect(t.resolve(), 'Lens · app.new');
      expect(t.resolve(_Upper()), 'Lens · APP.NEW');
    });

    test('equality by content', () {
      expect(const Text.literal('a'), const Text.literal('a'));
      expect(const Text.key('k', {'n': 1}), const Text.key('k', {'n': 1}));
      expect(const Text.key('k', {'n': 1}) == const Text.key('k', {'n': 2}), isFalse);
      expect(const Text.composite([Text.literal('a')]), const Text.composite([Text.literal('a')]));
    });
  });

  group('ActionModel', () {
    test('enabled and the reason when not', () {
      final a = ActionModel(label: const Text.literal('Save'), icon: 'save');
      var calls = 0;
      a.addListener(() => calls++);
      expect((a.enabled, a.disabledReason), (true, null));
      a.setEnabled(false, reason: const Text.literal('nothing changed'));
      expect(a.disabledReason, const Text.literal('nothing changed'));
      a.setEnabled(false, reason: const Text.literal('nothing changed'));
      expect(calls, 1);
      a.setEnabled(true);
      expect(a.disabledReason, isNull);
    });

    test('running while it runs; a second click meanwhile does nothing', () async {
      final done = Completer<void>();
      var runs = 0;
      final a = ActionModel(
        label: const Text.literal('Delete'),
        confirmation: const Text.literal('Delete this record?'),
        onRun: () {
          runs++;
          return done.future;
        },
      );
      final first = a.run();
      expect(a.running, isTrue);
      expect(a.canRun, isFalse);
      await a.run();
      done.complete();
      await first;
      expect((runs, a.running), (1, false));
    });

    test('a disabled action does not run', () async {
      var runs = 0;
      final a = ActionModel(label: const Text.literal('x'), enabled: false, onRun: () async => runs++);
      await a.run();
      expect(runs, 0);
    });
  });
}
