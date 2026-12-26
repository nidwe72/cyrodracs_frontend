import 'package:flutter/material.dart';

import '../core/action.dart';
import '../core/display.dart';
import '../core/notifier.dart';
import '../core/text.dart' as core;
import '../core/value_model.dart';
import '../widgets/action_button.dart';
import '../widgets/display/alert_widget.dart';
import '../widgets/display/badge_widget.dart';
import '../widgets/display/card_widget.dart';
import '../widgets/display/chip_widget.dart';
import '../widgets/display/display_widget.dart';
import '../widgets/display/status_dot_widget.dart';
import '../widgets/fields/checkbox_field.dart';
import '../widgets/fields/checkbox_group_field.dart';
import '../widgets/fields/completion_text_field.dart';
import '../widgets/fields/date_field.dart';
import '../widgets/fields/date_range_field.dart';
import '../widgets/fields/date_time_field.dart';
import '../widgets/fields/field_format.dart';
import '../widgets/fields/field_message.dart';
import '../widgets/fields/locked_value.dart';
import '../widgets/fields/multi_select_field.dart';
import '../widgets/fields/number_field.dart';
import '../widgets/fields/password_field.dart';
import '../widgets/fields/radio_group_field.dart';
import '../widgets/fields/rating_field.dart';
import '../widgets/fields/searchable_select_field.dart';
import '../widgets/fields/select_field.dart';
import '../widgets/fields/slider_field.dart';
import '../widgets/fields/text_input_field.dart';
import '../widgets/fields/time_field.dart';
import '../widgets/fields/toggle_field.dart';
import '../widgets/fields/year_month_field.dart';
import '../widgets/fields/year_picker_field.dart';
import '../widgets/test_id.dart';
import 'gallery_data_source.dart';

/// The widget gallery (widgetLibrary.md WG10.3): every field widget, the
/// display bits, the display widgets in every tone (WG8.1: Alert, Badge,
/// Chip, Card, status dot; `gallery.<widget>.<tone>`) and the action buttons on sample models and a fake data
/// source, so it runs without a backend. Reached in the library as the
/// Admin tab "Widgets". Two switches put every field into read-only and
/// give every field a message. Each entry has the test ID
/// `gallery.<entry>`; a widget's parts are named from it.
class WidgetGallery extends StatefulWidget {
  const WidgetGallery({super.key, this.data});

  /// The data source; null: [GalleryDataSource].
  final GalleryDataSource? data;

  @override
  State<WidgetGallery> createState() => _WidgetGalleryState();
}

/// One sample: its name (test ID `gallery.<name>`), its model and how the
/// widget is built on it.
class _Sample {
  _Sample(this.name, this.model, this.build);
  final String name;
  final ValueModel model;
  final Widget Function(String base) build;
}

class _WidgetGalleryState extends State<WidgetGallery> {
  late final GalleryDataSource _data = widget.data ?? GalleryDataSource();
  bool _readOnly = false;
  bool _messages = false;
  int _actionRuns = 0;

  late final List<_Sample> _samples = _buildSamples();
  late final List<ActionModel> _actions = _buildActions();

  /// The display widgets' sample values (the Messages switch reaches them).
  final _alertText = ValueModel<Object?>('This lens was also sold under another name.');
  final _badgeText = ValueModel<Object?>('PERSON');
  final _chipItems = ValueModel<Object?>(<Object?>['Nikon', 'Canon', 'Leica']);
  final _cardText = ValueModel<Object?>('A camera from 1980 with a titanium shutter.');
  final _dotText = ValueModel<Object?>('active');
  List<ValueModel<Object?>> get _displayModels => [_alertText, _badgeText, _chipItems, _cardText, _dotText];

  /// One display widget in every tone, each `gallery.<name>.<tone>`.
  Widget _tones(String name, DisplayWidget Function(DisplayTone tone, String base) build, {bool wrap = false}) {
    final items = [
      for (final t in DisplayTone.values)
        KeyedSubtree(key: ValueKey('$name.${t.name}'), child: testId('gallery.$name.${t.name}', build(t, 'gallery.$name.${t.name}'))),
    ];
    return wrap
        ? Wrap(spacing: 16, runSpacing: 8, children: [for (final i in items) SizedBox(width: 140, child: i)])
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final i in items) Padding(padding: const EdgeInsets.only(bottom: 8), child: i),
          ]);
  }

  static String _toneWords(DisplayTone t) => t.name[0].toUpperCase() + t.name.substring(1);

  static core.Text _l(String words) => core.Text.literal(words);

  List<_Sample> _buildSamples() {
    final text = ValueModel<String?>('Nikon F3');
    final email = ValueModel<String?>('someone@example.org');
    final longText = ValueModel<String?>('A camera from 1980.\nSecond line.');
    final password = ValueModel<String?>('secret');
    final number = ValueModel<Object?>(42);
    final date = ValueModel<String?>('2024-03-10');
    final time = ValueModel<String?>('09:45');
    final dateTime = ValueModel<String?>('2024-03-10T09:45');
    final dateRange = ValueModel<String?>('2024-03-10/2024-03-17');
    final yearMonth = ValueModel<String?>('2024-05');
    final year = ValueModel<num?>(1980);
    final select = ValueModel<String?>('green');
    final searchable = ValueModel<Map<String, dynamic>?>({'id': 2, 'label': 'Nikon F2'});
    final multi = ValueModel<List<String>>(['red', 'blue']);
    final radio = ValueModel<String?>('M');
    final group = ValueModel<List<String>>(['Mon']);
    final checkbox = ValueModel<bool>(true);
    final toggle = ValueModel<bool>(false);
    final slider = ValueModel<double?>(30);
    final rating = ValueModel<int?>(3);
    final path = ValueModel<String?>('name');
    const colours = ['red', 'green', 'blue'];
    return [
      _Sample('text', text, (b) => TextInputField(model: text, label: _l('Text'))),
      _Sample('email', email,
          (b) => TextInputField(model: email, label: _l('E-mail'), keyboardType: TextInputType.emailAddress)),
      _Sample('textarea', longText,
          (b) => TextInputField(model: longText, label: _l('Long text'), maxLines: 3, alignLabelWithHint: true)),
      _Sample('password', password, (b) => PasswordField(model: password, label: _l('Password'))),
      _Sample('number', number, (b) => NumberField(model: number, label: _l('Number'))),
      _Sample('date', date, (b) => DateField(model: date, label: _l('Date'))),
      _Sample('time', time, (b) => TimeField(model: time, label: _l('Time'))),
      _Sample('dateTime', dateTime, (b) => DateTimeField(model: dateTime, label: _l('Date and time'))),
      _Sample('dateRange', dateRange, (b) => DateRangeField(model: dateRange, label: _l('Date range'))),
      _Sample('yearMonth', yearMonth, (b) => YearMonthField(model: yearMonth, label: _l('Year and month'))),
      _Sample('year', year, (b) => YearPickerField(model: year, label: _l('Year'), testIdBase: b)),
      _Sample('select', select, (b) => SelectField(model: select, label: _l('Select'), options: colours)),
      _Sample(
          'completionText',
          path,
          (b) => CompletionTextField(
                model: path,
                label: _l('Text with completions'),
                prefix: 'Contact.',
                testIdBase: b,
                completions: const [
                  FieldCompletion('name', javaType: 'String'),
                  FieldCompletion('lastName', javaType: 'String'),
                  FieldCompletion('nationality', leaf: false, javaType: 'Country'),
                ],
              )),
      _Sample(
          'searchableSelect',
          searchable,
          (b) => SearchableSelectField(
              model: searchable,
              label: _l('Searchable select'),
              elementCode: 'camera',
              testIdBase: b,
              fetchPage: (term) async {
                final page = await _data.candidates('camera', const {}, search: term);
                return (items: [for (final i in page.items) Map<String, dynamic>.of(i)], totalCount: page.total);
              })),
      _Sample('multiSelect', multi,
          (b) => MultiSelectField(model: multi, label: _l('Multi-select'), options: colours)),
      _Sample('radioGroup', radio,
          (b) => RadioGroupField(model: radio, label: _l('Radio group'), options: const ['S', 'M', 'L'])),
      _Sample('checkboxGroup', group,
          (b) => CheckboxGroupField(model: group, label: _l('Checkbox group'), options: const ['Mon', 'Tue', 'Wed'])),
      _Sample('checkbox', checkbox, (b) => CheckboxField(model: checkbox, label: _l('Checkbox'))),
      _Sample('toggle', toggle, (b) => ToggleField(model: toggle, label: _l('Toggle'))),
      _Sample('slider', slider, (b) => SliderField(model: slider, label: _l('Slider'), min: 0, max: 100)),
      _Sample('rating', rating, (b) => RatingField(model: rating, label: _l('Rating'), max: 5)),
    ];
  }

  List<ActionModel> _buildActions() {
    Future<void> count() async => setState(() => _actionRuns++);
    Future<void> slow() => Future.delayed(const Duration(seconds: 1), count);
    return [
      ActionModel(label: _l('Save'), icon: 'save', onRun: count),
      ActionModel(label: _l('Delete'), icon: 'delete', onRun: count, confirmation: _l('Delete the sample?')),
      ActionModel(label: _l('Add'), icon: 'add', onRun: count),
      ActionModel(label: _l('Remove'), icon: 'remove', onRun: count),
      ActionModel(label: _l('Publish'), onRun: count, enabled: false, disabledReason: _l('Nothing to publish.')),
      ActionModel(label: _l('Slow'), onRun: slow),
    ];
  }

  void _setReadOnly(bool v) {
    setState(() => _readOnly = v);
    for (final s in _samples) {
      s.model.readOnly = v;
    }
  }

  void _setMessages(bool v) {
    setState(() => _messages = v);
    for (final s in _samples) {
      s.model.message = v ? const core.Text.literal('A message for this field.') : null;
    }
    for (final m in _displayModels) {
      m.message = v ? const core.Text.literal('A message for this field.') : null;
    }
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 8),
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      );

  Widget _entry(String name, Widget child, {CoreNotifier? model, String Function()? value}) {
    final base = 'gallery.$name';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 140, child: Padding(padding: const EdgeInsets.only(top: 12), child: Text(name))),
        Expanded(child: testId(base, child)),
        if (model != null && value != null)
          SizedBox(
              width: 220,
              child: Padding(
                  padding: const EdgeInsets.only(left: 12, top: 12),
                  child: _ModelText(model: model, text: value))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = _actions;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Every widget of the library on sample values, without a backend.',
                style: Theme.of(context).textTheme.bodyMedium),
            Row(children: [
              testId('gallery.readOnly', Switch(value: _readOnly, onChanged: _setReadOnly)),
              const Text('Read-only'),
              const SizedBox(width: 24),
              testId('gallery.messages', Switch(value: _messages, onChanged: _setMessages)),
              const Text('Messages'),
            ]),
            _section('Input'),
            for (final s in _samples)
              _entry(s.name, KeyedSubtree(key: ValueKey(s.name), child: s.build('gallery.${s.name}')),
                  model: s.model, value: () => 'value: ${_show(s.model.value)}'),
            _section('Display'),
            _entry('label', Text(_labelText('Name', mandatory: false))),
            _entry('mandatoryLabel', Text(_labelText('Name', mandatory: true))),
            _entry('lockedValue',
                LockedValue(label: _l('Producer'), text: 'Nikon', testIdBase: 'gallery.lockedValue')),
            _entry(
                'lockedMissing',
                LockedValue(
                    label: _l('Producer'),
                    text: '(record 7 not found)',
                    missing: true,
                    testIdBase: 'gallery.lockedMissing')),
            _entry(
                'fieldMessage',
                const FieldMessage(
                    testIdBase: 'gallery.fieldMessage',
                    message: 'Too short.',
                    child: TextField(decoration: InputDecoration(labelText: 'With a message')))),
            _section('Display widgets'),
            _entry('alert', _tones('alert',
                (t, b) => AlertWidget(model: _alertText, tone: t, label: _l(_toneWords(t)), testIdBase: b))),
            _entry('badge', _tones('badge',
                (t, b) => BadgeWidget(model: _badgeText, tone: t, label: _l(_toneWords(t)), testIdBase: b), wrap: true)),
            _entry('chip', _tones('chip',
                (t, b) => ChipWidget(model: _chipItems, tone: t, label: _l(_toneWords(t)), testIdBase: b))),
            _entry('card', _tones('card',
                (t, b) => CardWidget(model: _cardText, tone: t, label: _l(_toneWords(t)), testIdBase: b))),
            _entry('statusDot', _tones('statusDot',
                (t, b) => StatusDotWidget(model: _dotText, tone: t, label: _l(_toneWords(t)), testIdBase: b), wrap: true)),
            _section('Actions'),
            _entry('actionSave', ActionButton(action: a[0])),
            _entry('actionDelete', ActionButton(action: a[1], kind: ActionButtonKind.text, destructive: true)),
            _entry('actionAdd', Align(alignment: Alignment.centerLeft, child: ActionButton(action: a[2], kind: ActionButtonKind.icon))),
            _entry('actionRemove', Align(alignment: Alignment.centerLeft, child: ActionButton(action: a[3], kind: ActionButtonKind.cellIcon))),
            _entry('actionDisabled', ActionButton(action: a[4])),
            _entry('actionRunning', ActionButton(action: a[5], showRunning: true)),
            testId('gallery.actionRuns', Text('Actions run: $_actionRuns')),
          ]),
        ),
      ),
    );
  }

  /// A label as the form shows it: mandatory fields with " *".
  static String _labelText(String label, {required bool mandatory}) => mandatory ? '$label *' : label;

  static String _show(Object? v) {
    if (v is Map) return '${v['label']} (#${v['id']})';
    final t = displayText(v);
    return t.isEmpty ? '–' : t;
  }
}

/// Text that is drawn again when [model] changes.
class _ModelText extends StatefulWidget {
  const _ModelText({required this.model, required this.text});
  final CoreNotifier model;
  final String Function() text;

  @override
  State<_ModelText> createState() => _ModelTextState();
}

class _ModelTextState extends State<_ModelText> {
  @override
  void initState() {
    super.initState();
    widget.model.addListener(_changed);
  }

  @override
  void dispose() {
    widget.model.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) =>
      Text(widget.text(), style: Theme.of(context).textTheme.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis);
}
