# cyrodracs_frontend

The web frontend of the cyrodracs framework as a **Flutter library**
(GraphQL client, list views, forms, the configuration editor). It has no
`main()` and no `web/` folder: an application depends on it and starts it,
for example [photracs_frontend](https://github.com/nidwe72/photracs_frontend):

```dart
import 'package:cyrodracs_frontend/cyrodracs_frontend.dart';

void main() => runCyrodracsApp(fallbackName: 'photracs');
```

Build defines: `BACKEND_URL` (backend address, default
`http://localhost:8080`; GraphQL at `/graphql`) and `E2E=true` (semantics tree for UI tests).

## Releases

Applications depend on a release tag `vX.Y.Z` of this repo (git dependency);
`version:` in `pubspec.yaml` equals the tag. For local work an application
uses an ignored `pubspec_overrides.yaml` with the path `../cyrodracs_frontend`.
A new release: raise `version:`, commit, `git tag -a vX.Y.Z`, then point the
application's `ref:` at it (Developer Guide, how-tos).

## Tests

`flutter test` (widget and model tests; `test/boundary_test.dart` checks
that `lib/` names no application and has no `main()`).
