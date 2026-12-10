# Progress

- 2026-12-10: Survey: every mention of the label (Serena's pattern search, any case), the
  helper, its tests in `tests/test-pr-steward.sh`, the label's section in `docs/workflows.md`,
  and the label and its events on GitHub. Plan written.
- 2026-12-10: Renamed with Serena's `replace_in_files` (43 places in 15 files, and the four
  `Steward-In-Progress` of the case checks), outside `docs/plans/` and the vendored copies,
  which `scripts/sync-components.sh` then wrote. The fixture of labels that are not this one
  in `tests/test-pr-steward.sh` now also has the former name.
- 2026-12-10: Documentation: the section's heading and both links to it, a bullet on what
  becomes of the old label (`docs/workflows.md`), the sentence of `docs/limitations.md` on
  what GitHub has seen, the row of `docs/testing.md`.
- 2026-12-10: Pass: `tests/validate-workflows.sh` (Fabro 0.423.0-nightly.0, installed with
  `scripts/fabro-version.sh install`), `scripts/sync-components.sh --check`,
  `tests/test-pr-steward.sh`, `test-logical-commits`, `test-workflow-toml`,
  `test-effort-levels`, `test-fork-state`, `test-model-aliases`, `test-pipeline-order`,
  `test-review-loop`, `shellcheck -S warning` on the scripts CI lists, and
  `node --check tests/acp-smoke.mjs`.
- 2026-12-10: On scratch copies of the tree, `tests/test-pr-steward.sh` fails 27 checks
  against the helper of the merge base, and 2 ("... the pull request gets it", "... which
  stays") against a helper that takes `steward-in-progress` for this label too.
- 2026-12-10: Not run: `docker/build.sh` and `tests/test-image.sh` (`docker info` fails, no
  daemon).
