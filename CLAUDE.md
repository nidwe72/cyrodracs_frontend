# cyrodracs frontend

Flutter/Dart web frontend of the cyrodracs framework as a **library**
(repo split E5a): no `main()`, no `web/`. Applications start it with
`runCyrodracsApp(fallbackName: …)` (`lib/cyrodracs_frontend.dart`); the
photracs app is `../photracs_frontend`. Backend address: build define `BACKEND_URL`
(default `http://localhost:8080`, GraphQL at `/graphql`). Tables use `trina_grid`.

- **Specs live in `../cyrodracs_docs/docs/specs/`.** A comment like
  `` `components.md` C1.3 `` or `CF3.4.3` means the heading with that ID in
  that spec file.
- Run: `../photracs_frontend/start-frontend.sh` (Chrome; needs the backend
  on port 8080); it builds on this working copy through the app's ignored
  `pubspec_overrides.yaml`. Tests here: `flutter test`.
  Flutter SDK: `/home/nidwe72/development/flutter`.
- Releases: `version:` in `pubspec.yaml` = git tag `vX.Y.Z` (local tag
  first; pushed only on the user's word). Never move a pushed tag. After a
  tag, `lib/`, `pubspec.yaml` and `pubspec.lock` change only with a new
  release.
- After changing spec-relevant behaviour, update the spec in `cyrodracs_docs`
  and run `../cyrodracs_docs/build.sh check`; it also lists guide pages
  whose code changed — update those too (`../cyrodracs_docs/CLAUDE.md`, "Done rule").

Workspace overview: `../CLAUDE.md`.
