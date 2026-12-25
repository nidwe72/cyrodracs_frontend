// Value, record and list models (widgetLibrary.md WG4.1, WG4.3).
import 'package:cyrodracs_frontend/core/list_model.dart';
import 'package:cyrodracs_frontend/core/record_model.dart';
import 'package:cyrodracs_frontend/core/text.dart';
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ValueModel', () {
    test('notifies on a change only', () {
      final m = ValueModel<int>(1);
      var calls = 0;
      m.addListener(() => calls++);
      m.value = 1;
      m.value = 2;
      m.readOnly = true;
      m.message = const Text.literal('too big');
      m.message = const Text.literal('too big');
      expect(calls, 3);
      expect((m.value, m.readOnly, m.message), (2, true, const Text.literal('too big')));
    });

    test('a removed listener is not called', () {
      final m = ValueModel<String>('a');
      var calls = 0;
      void l() => calls++;
      m.addListener(l);
      m.removeListener(l);
      m.value = 'b';
      expect(calls, 0);
      expect(m.listenerCount, 0);
    });
  });

  group('RecordModel', () {
    test('dirty uses formValuesEqual; touched is separate from dirty', () {
      final r = RecordModel({'price': '12.50', 'name': 'Zeiss', 'tags': <String>[]});
      expect(r.isDirty, isFalse);
      r.setValue('price', 12.5);
      expect(r.isDirty, isFalse, reason: '"12.50" == 12.5 as today');
      expect(r.touched, {'price'});
      r.setValue('name', 'Leitz');
      expect(r.isDirty, isTrue);
      expect(r.isFieldDirty('name'), isTrue);
      r.setValue('name', 'Zeiss');
      expect(r.isDirty, isFalse, reason: 'back at the start value');
      expect(r.touched, {'price', 'name'}, reason: 'still touched');
      r.setValue('extra', '');
      expect(r.isDirty, isFalse, reason: 'empty text is no value');
    });

    test('a value set without touch is not touched (evaluated values)', () {
      final r = RecordModel();
      r.setValue('producer.name', 'Nikon', touch: false);
      expect(r.touched, isEmpty);
      r.touch('note');
      expect(r.touched, {'note'});
    });

    test('reset starts over', () {
      final r = RecordModel({'a': 1})..setValue('a', 2);
      r.reset({'a': 2});
      expect(r.isDirty, isFalse);
      expect(r.touched, isEmpty);
      expect(r.startValues, {'a': 2});
    });

    test('field state: visible, editable, message; notifies on a change only', () {
      final r = RecordModel();
      var calls = 0;
      r.addListener(() => calls++);
      expect(r.fieldState('x'), const FieldState());
      r.setFieldState('x', const FieldState(visible: false, message: Text.literal('hidden')));
      r.setFieldState('x', const FieldState(visible: false, message: Text.literal('hidden')));
      expect(calls, 1);
      expect(r.fieldState('x').editable, isTrue);
      expect(r.fieldState('x').copyWith(clearMessage: true).message, isNull);
    });

    test('field listeners hear only their field', () {
      final r = RecordModel({'a': 1, 'b': 2});
      final heard = <String>[];
      void la() => heard.add('a');
      r.addFieldListener('a', la);
      r.addFieldListener('b', () => heard.add('b'));
      r.setValue('a', 5);
      r.setValue('a', 5);
      r.setFieldState('b', const FieldState(editable: false));
      expect(heard, ['a', 'b']);
      r.removeFieldListener('a', la);
      expect(r.fieldListenerCount('a'), 0);
    });
  });

  group('ListModel', () {
    test('items, search, page and total', () {
      final l = ListModel<String>(items: ['a', 'b'], total: 40);
      var calls = 0;
      l.addListener(() => calls++);
      expect((l.length, l.total, l.page, l.search), (2, 40, 0, ''));
      l.page = 3;
      l.search = 'zei';
      expect(l.page, 0, reason: 'a new search starts at the first page');
      l.setItems(['zeiss'], total: 1);
      expect(l.items, ['zeiss']);
      expect((l.total, l[0]), (1, 'zeiss'));
      l.add('zeiss jena');
      l.removeAt(0);
      l.setItem(0, 'Zeiss Jena');
      expect(l.items, ['Zeiss Jena']);
      expect(l.total, 1);
      expect(calls, 6);
    });
  });
}
