/// Base URL of the cyrodracs backend, without trailing slash.
///
/// Set at build time with `--dart-define=BACKEND_URL=http://host:port`;
/// the UI tests use this to point a build at their own backend
/// (`testing.md` T4.1).
const backendUrl = String.fromEnvironment(
  'BACKEND_URL',
  defaultValue: 'http://localhost:8080',
);
