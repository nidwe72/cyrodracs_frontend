// A small hand-built configuration for the AppView harness
// (test/support/app_harness.dart; widgetLibrary.md WG7, phase WB4a-0).
//
// Modelled on the demo's configuration (cyrodracs_demo/db/demo.sql), reduced
// to what the editor-stack tests need: the list view "events" opens
// eventForm; eventForm has a plain select (series), a select whose options
// depend on series (venue, reloadOnChangeOf series, like the demo's
// venuesOfOrganiser), a long text and the table "registrations" whose rows
// open registrationForm (parentReference event, as in the demo). The shape
// is the answer of AppConfigService.fetchTree (fragment AppConfigFields).

/// The `appConfig` answer.
Map<String, dynamic> eventsAppConfig() => {
      'id': 1,
      'code': 'appConfig',
      'version': '1:1',
      'dataForms': [
        {
          'id': 100,
          'code': 'eventForm',
          'entity': 'EVENT',
          'label': 'Event',
          'elements': [
            _element(101, 'series', 'ENTITY_SELECT',
                provider: 'allSeries', renderer: 'seriesCaption', mandatory: true),
            _element(102, 'description', 'TEXTAREA'),
            _element(103, 'venue', 'ENTITY_SELECT',
                provider: 'venuesOfOrganiser', renderer: 'addressCaption', reloadOnChangeOf: ['series']),
            {
              ..._element(104, 'registrations', 'GRID', binding: null),
              'parentReference': 'event',
              'dataFormRef': 'registrationForm',
              'tableColumns': [
                {'id': 1041, 'code': 'col_comment', 'key': 'comment', 'header': 'Comment'},
                {'id': 1042, 'code': 'col_paid', 'key': 'paid', 'header': 'Paid'},
              ],
            },
          ],
        },
        {
          'id': 200,
          'code': 'registrationForm',
          'entity': 'REGISTRATION',
          'label': 'Registration',
          'elements': [
            _element(201, 'event', 'ENTITY_SELECT',
                provider: 'allEvents', renderer: 'eventCaption', mandatory: true),
            _element(202, 'comment', 'TEXTAREA'),
            _element(203, 'paid', 'CHECKBOX'),
          ],
        },
      ],
      'entityProviders': <dynamic>[],
      'entityRenderers': <dynamic>[],
      'expressions': <dynamic>[],
      'viewNodes': [
        {
          'id': 300,
          'parentId': null,
          'code': 'events',
          'type': 'ENTITY_LIST',
          'label': 'Events',
          'dataFormRef': 'eventForm',
          'allowAdd': true,
          'tableColumns': [
            {'id': 301, 'code': 'col_description', 'key': 'description', 'header': 'Description'},
          ],
        },
      ],
    };

Map<String, dynamic> _element(int id, String code, String type,
        {Object? binding = '',
        String? provider,
        String? renderer,
        bool mandatory = false,
        List<String> reloadOnChangeOf = const []}) =>
    {
      'id': id,
      'code': code,
      'type': type,
      'dataBinding': binding == '' ? code : binding,
      'entityProviderRef': provider,
      'entityRendererRef': renderer,
      'mandatory': mandatory,
      'editable': true,
      'bindingProblem': null,
      'options': <String>[],
      'parentReference': null,
      'dataFormRef': null,
      'allowAdd': true,
      'reloadOnChangeOf': reloadOnChangeOf,
      'visibilityRule': null,
      'editabilityRule': null,
      'validityRule': null,
      'tableColumns': <dynamic>[],
      'contextBindings': <dynamic>[],
    };

/// The stored events (rows of the list and records of eventForm).
Map<int, Map<String, dynamic>> seedEvents() => {
      1: {'series': 1, 'description': 'Summer party', 'venue': 11},
    };

/// The options of the plain selects, by provider (the harness puts them
/// into the first evaluation, as the server does).
const seedOptions = <String, List<Map<String, dynamic>>>{
  'allSeries': [
    {'id': 1, 'label': 'Summer party'},
    {'id': 2, 'label': 'Winter ball'},
  ],
  // Not used while the evaluation sends venue's filtered options
  'venuesOfOrganiser': [
    {'id': 11, 'label': 'Town hall'},
    {'id': 12, 'label': 'Harbour'},
    {'id': 21, 'label': 'Castle'},
  ],
  'allEvents': [
    {'id': 1, 'label': 'Summer party 2025'},
  ],
};

/// The venues of a series: what the evaluation answers for venue (the
/// filtered options), by the series id in the form state.
const venuesOfSeries = <String, List<Map<String, dynamic>>>{
  '1': [
    {'id': 11, 'label': 'Town hall'},
    {'id': 12, 'label': 'Harbour'},
  ],
  '2': [
    {'id': 21, 'label': 'Castle'},
  ],
};
