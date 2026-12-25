// The event tree (widgetLibrary.md WG11.2, WG11.3): one test per rule.
import 'package:cyrodracs_frontend/core/events.dart';
import 'package:flutter_test/flutter_test.dart';

class Saved extends CyEvent {
  final String what;
  Saved(this.what);
}

void main() {
  late CoreNode app, frame, form, element;
  late List<String> log;

  setUp(() {
    app = CoreNode(name: 'app');
    frame = CoreNode(name: 'frame', parent: app);
    form = CoreNode(name: 'form', parent: frame);
    element = CoreNode(name: 'element', parent: form);
    log = [];
  });

  test('an event climbs synchronously, innermost first', () {
    for (final n in [app, frame, form, element]) {
      n.on<ValueChanged>((e) => log.add('${n.name}:${e.key}'));
    }
    element.emit(ValueChanged('name'));
    expect(log, ['element:name', 'form:name', 'frame:name', 'app:name']);
  });

  test('the source is the emitting node', () {
    CoreNode? source;
    app.on<CyEvent>((e) => source = e.source);
    form.emit(Saved('x'));
    expect(source, same(form));
  });

  test('on<T>() hears only its type and stops after cancel', () {
    final sub = app.on<Saved>((e) => log.add('saved ${e.what}'));
    app.on<ValueChanged>((e) => log.add('changed'));
    element.emit(Saved('a'));
    sub.cancel();
    expect(sub.isActive, isFalse);
    element.emit(Saved('b'));
    expect(log, ['saved a']);
    expect(app.listenerCount, 1);
  });

  test('events raised during a delivery wait until it ends', () {
    form.on<ValueChanged>((e) {
      log.add('form:${e.key}');
      if (e.key == 'a') element.emit(ValueChanged('b'));
    });
    app.on<ValueChanged>((e) => log.add('app:${e.key}'));
    element.emit(ValueChanged('a'));
    expect(log, ['form:a', 'app:a', 'form:b', 'app:b']);
  });

  test('a listener that throws is logged and skipped', () {
    final errors = <Object>[];
    final saved = CoreNode.onListenerError;
    CoreNode.onListenerError = (error, stack) => errors.add(error);
    addTearDown(() => CoreNode.onListenerError = saved);
    form.on<ValueChanged>((e) => throw StateError('boom'));
    form.on<ValueChanged>((e) => log.add('second'));
    app.on<ValueChanged>((e) => log.add('app'));
    element.emit(ValueChanged('x'));
    expect(log, ['second', 'app']);
    expect(errors.single, isA<StateError>());
    // the queue is free again afterwards
    element.emit(ValueChanged('y'));
    expect(log, ['second', 'app', 'second', 'app']);
  });

  test('handling an event stops it for outer nodes only', () {
    form.on<ValueChanged>((e) {
      log.add('form 1');
      e.stop();
    });
    form.on<ValueChanged>((e) => log.add('form 2'));
    frame.on<ValueChanged>((e) => log.add('frame'));
    element.emit(ValueChanged('x'));
    expect(log, ['form 1', 'form 2']);
  });

  test('a parent link set later is followed (a child frame under its parent)', () {
    final child = CoreNode(name: 'child frame');
    frame.on<Saved>((e) => log.add('parent frame'));
    child.emit(Saved('row'));
    expect(log, isEmpty);
    child.parent = frame;
    child.emit(Saved('row'));
    expect(log, ['parent frame']);
  });

  test('a command goes to one known target', () {
    final sub = form.onCommand('reload', (args) => log.add('reload ${args['why']}'));
    expect(form.command('reload', {'why': 'saved'}), isTrue);
    expect(frame.command('reload'), isFalse, reason: 'only the target handles it');
    sub.cancel();
    expect(form.command('reload'), isFalse);
    expect(log, ['reload saved']);
  });
}
