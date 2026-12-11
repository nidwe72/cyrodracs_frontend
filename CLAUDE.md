# cyrodracs frontend

Flutter/Dart web frontend for the cyrodracs backend (GraphQL at
`http://localhost:8080/graphql`). Tables use `trina_grid`.

- **Specs live in `../cyrodracs_docs/docs/specs/`.** A comment like
  `` `components.md` C1.3 `` or `CF3.4.3` means the heading with that ID in
  that spec file.
- Run: `./start-frontend.sh` (Chrome; needs the backend on port 8080).
  Flutter SDK: `/home/nidwe72/development/flutter`.
- After changing spec-relevant behaviour, update the spec in `cyrodracs_docs`
  and run `../cyrodracs_docs/build.sh check`; it also lists guide pages
  whose code changed — update those too (`../cyrodracs_docs/CLAUDE.md`, "Done rule").

Workspace overview: `../CLAUDE.md`.
