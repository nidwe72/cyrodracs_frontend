import 'package:cyrodracs_frontend/admin/admin_tab.dart';
import 'package:cyrodracs_frontend/gallery/widget_gallery.dart';
import 'package:cyrodracs_frontend/widgets/fields/completion_text_field.dart';
import 'package:cyrodracs_frontend/widgets/action_button.dart';
import 'package:cyrodracs_frontend/widgets/display/alert_widget.dart';
import 'package:cyrodracs_frontend/widgets/display/badge_widget.dart';
import 'package:cyrodracs_frontend/widgets/display/card_widget.dart';
import 'package:cyrodracs_frontend/widgets/display/chip_widget.dart';
import 'package:cyrodracs_frontend/widgets/display/status_dot_widget.dart';
import 'package:cyrodracs_frontend/widgets/fields/checkbox_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/checkbox_group_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/date_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/date_range_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/date_time_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/field_message.dart';
import 'package:cyrodracs_frontend/widgets/fields/locked_value.dart';
import 'package:cyrodracs_frontend/widgets/fields/multi_select_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/number_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/password_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/radio_group_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/rating_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/searchable_select_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/select_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/slider_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/text_input_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/time_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/toggle_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/year_month_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/year_picker_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/finders.dart';

/// The widget gallery (widgetLibrary.md WG10.3): every widget on sample
/// models, no backend; the Admin tab "Widgets".
void main() {
  Future<void> pumpGallery(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 6000); // the display widgets (WB6) made it longer
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: WidgetGallery())));
    await tester.pumpAndSettle();
  }

  testWidgets('shows every field widget, the display bits and the action buttons', (tester) async {
    await pumpGallery(tester);
    final types = <Type, int>{
      TextInputField: 3,
      PasswordField: 1,
      NumberField: 1,
      DateField: 1,
      TimeField: 1,
      DateTimeField: 1,
      DateRangeField: 1,
      YearMonthField: 1,
      YearPickerField: 1,
      SelectField: 1,
      CompletionTextField: 1,
      SearchableSelectField: 1,
      MultiSelectField: 1,
      RadioGroupField: 1,
      CheckboxGroupField: 1,
      CheckboxField: 1,
      ToggleField: 1,
      SliderField: 1,
      RatingField: 1,
      LockedValue: 2,
      FieldMessage: 1,
      ActionButton: 6,
    };
    for (final t in types.entries) {
      expect(find.byType(t.key), findsNWidgets(t.value), reason: '${t.key}');
    }
    expect(find.text('Name *'), findsOneWidget, reason: 'the mandatory label');
    expect(byTestId('gallery.year.up'), findsOneWidget, reason: 'parts named from the entry');
  });

  testWidgets('shows the display widgets in every tone (WG8.1)', (tester) async {
    await pumpGallery(tester);
    for (final t in [AlertWidget, BadgeWidget, ChipWidget, CardWidget, StatusDotWidget]) {
      expect(find.byType(t), findsNWidgets(5), reason: '$t');
    }
    for (final w in ['alert', 'badge', 'chip', 'card', 'statusDot']) {
      for (final tone in ['neutral', 'primary', 'success', 'warning', 'error']) {
        expect(byTestId('gallery.$w.$tone'), findsOneWidget, reason: '$w.$tone');
        expect(byTestId('gallery.$w.$tone.display'), findsOneWidget, reason: '$w.$tone part');
      }
    }
    expect(byTestId('gallery.chip.warning.chip.2'), findsOneWidget, reason: 'one chip per item');
  });

  testWidgets('a change shows in the model\'s value', (tester) async {
    await pumpGallery(tester);
    await tester.enterText(find.descendant(of: byTestId('gallery.text'), matching: find.byType(TextField)), 'Leica');
    await tester.pump();
    expect(find.text('value: Leica'), findsOneWidget);
    await tester.tap(byTestId('gallery.year.up'));
    await tester.pump();
    expect(find.text('value: 1981'), findsOneWidget);
  });

  testWidgets('read-only and messages switch every field', (tester) async {
    await pumpGallery(tester);
    await tester.tap(byTestId('gallery.messages'));
    await tester.pump();
    // 21 fields and the display widgets in five tones each
    expect(find.text('A message for this field.'), findsNWidgets(21 + 25));
    await tester.tap(byTestId('gallery.readOnly'));
    await tester.pump();
    await tester.tap(find.descendant(of: byTestId('gallery.checkbox'), matching: find.byType(Checkbox)));
    await tester.pump();
    expect(find.text('value: true'), findsWidgets);
    expect(byTestId('gallery.searchableSelect.value'), findsOneWidget, reason: 'locked');
  });

  testWidgets('the searchable select searches the fake data source', (tester) async {
    await pumpGallery(tester);
    final search = find.descendant(of: byTestId('gallery.searchableSelect'), matching: find.byType(TextField));
    await tester.tap(search);
    await tester.pumpAndSettle();
    await tester.enterText(search, 'nikon f3');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: byTestId('gallery.searchableSelect.option'), matching: find.text('Nikon F3')));
    await tester.pumpAndSettle();
    expect(find.text('value: Nikon F3 (#3)'), findsOneWidget);
  });

  testWidgets('actions: run, confirmation, disabled with its reason', (tester) async {
    await pumpGallery(tester);
    await tester.tap(find.descendant(of: byTestId('gallery.actionSave'), matching: find.text('Save')));
    await tester.pump();
    expect(find.text('Actions run: 1'), findsOneWidget);
    await tester.tap(find.descendant(of: byTestId('gallery.actionDelete'), matching: find.text('Delete')));
    await tester.pumpAndSettle();
    expect(find.text('Delete the sample?'), findsOneWidget);
    await tester.tap(byTestId('dialog.cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Actions run: 1'), findsOneWidget);
    await tester.tap(find.descendant(of: byTestId('gallery.actionDelete'), matching: find.text('Delete')));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('dialog.confirm'));
    await tester.pumpAndSettle();
    expect(find.text('Actions run: 2'), findsOneWidget);
    final disabled = tester.widget<ElevatedButton>(
        find.descendant(of: byTestId('gallery.actionDisabled'), matching: find.byType(ElevatedButton)));
    expect(disabled.onPressed, isNull);
    expect(find.byTooltip('Nothing to publish.'), findsOneWidget);
    await tester.tap(find.descendant(of: byTestId('gallery.actionRunning'), matching: find.text('Slow')));
    await tester.pump();
    expect(find.descendant(of: byTestId('gallery.actionRunning'), matching: find.byType(CircularProgressIndicator)),
        findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Actions run: 3'), findsOneWidget);
  });

  testWidgets('the Admin tab has the sub-tab "Widgets" after the config tabs', (tester) async {
    installFakeGraphQl((op, vars) => null);
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AdminTab())));
    await tester.pumpAndSettle();
    final tabs = tester.widget<TabBar>(find.byType(TabBar)).tabs.map((t) => (t as Tab).text).toList();
    expect(tabs, ['Config editor', 'Config issues', 'Widgets']);
    await tester.tap(find.text('Widgets'));
    await tester.pumpAndSettle();
    expect(find.byType(WidgetGallery), findsOneWidget);
  });
}
