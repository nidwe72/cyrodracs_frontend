# Fonts for the golden tests

The golden tests (`../gallery_golden_test.dart`) draw text and icons with
real fonts instead of the test font, so the pictures show what a user
sees. The files are copies from the Flutter SDK
(`bin/cache/artifacts/material_fonts`), kept here so that the pictures do
not change with the SDK's font cache and a fresh clone or a CI runner
needs nothing else. They are used by tests only, never shipped with the
library.

| File | Font | Licence |
|---|---|---|
| `Roboto-Regular.ttf`, `Roboto-Italic.ttf`, `Roboto-Medium.ttf`, `Roboto-Bold.ttf` | Roboto, by Google | Apache License 2.0, `Roboto_LICENSE.txt` |
| `MaterialIcons-Regular.otf` | Material Icons, by Google | Creative Commons Attribution 4.0 (as shipped with the Flutter SDK), `MaterialIcons_LICENSE.txt` |
