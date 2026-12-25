# Gate baseline for the widget library budgets

`widgetLibrary.md` WG9.4: the full gate may grow by at most 5 minutes over
the widget library work (T0). This is the baseline, taken in phase WB1a
(2026-12-25) from the last green full gate before the first core code.

`cyrodracs/tools/gate-compare.py` compares the checks, counts and tests of
two runs, not their times, so the times are copied from the runs'
`timings.tsv`.

## The run

- `photracs/tools/gate.sh full --strict`, GREEN, 2026-12-25 15:08,
  folder `photracs/.cache/gate/2026-12-25T14-57-27`, framework gate
  folders `cyrodracs/.cache/gate/2026-12-25T14-57-27-prepare` and
  `…/2026-12-25T15-07-49-run`.
- Commits: cyrodracs c47add6, cyrodracs_frontend 88cec8b, photracs
  ac9a2de, photracs_tests_ui 61e49a1, photracs_frontend a394dba.
- **Wall time 635 s.** In that run some lanes were skipped as unchanged
  since an earlier green run (flutter, demo, demo release, demo UI,
  importer); their times come from the newest run in which they ran.

## Seconds per lane

| Lane | Seconds | Run |
|---|---:|---|
| framework-prepare (fw:framework 6.0, demo-ui-build 42.5) | 48.9 | 14-57-27 |
| backend | 30.0 | 14-57-27 |
| webapp | 5.1 | 14-57-27 |
| release | 0.7 | 14-57-27 |
| appdocs | 4.4 | 14-57-27 |
| pushed | 3.1 | 14-57-27 |
| migrations, ledger, config-diff, snapshot | 0.4 | 14-57-27 |
| ui (2 shards, 174 tests; the longest lane) | 570.0 | 14-57-27 |
| framework-gate (run stage) | 13.5 | 14-57-27 |
| importer | 44.7 | 14-34-02 |
| fw:flutter (134 library tests) | 17.5 | 14-52-50-run |
| fw:demo (264 tests) | 20.2 | 14-52-50-run |
| fw:demo-release | 43.8 | 14-52-50-run |
| fw:demo-ui (58 tests) | 208.3 | 14-52-50-run |
| fw:docs | 13.2 | 15-07-49-run |
| fw:demo-docs | 1.3 | 15-07-49-run |

The lanes run in parallel; the wall time follows the UI lane (from +51 s
to +621 s) plus the framework gate's run stage.
