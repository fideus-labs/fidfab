# Findings

- The label's name is in one place that acts on it: `label=` in
  `docker/rootfs/usr/local/bin/fidfab-pr-label`. Everything else that names it is a stage
  title (`mark` in `components/pr-steward.fabro`, `unmark` in
  `components/logical-commits.fabro`), a comment, a test or documentation. No test reads the
  stage titles, and `docs/graphs/*.svg` do not have them (`fabro graph` draws an import as one
  node).
- The helper is in the image, so the name changes when the image is rebuilt
  (`docker/build.sh`), not when the workflows are updated: this run's own pull request is
  labelled `steward-in-progress`, by the image it runs in.
- GitHub, read on 2026-12-10 (`gh label list`, `gh pr list`, `gh api .../issues/<n>/events`):
  `fideus-labs/fidfab` has the label `steward-in-progress`, yellow and described as the
  helper creates it. Pull request #50 was labelled at 14:56 and unlabelled at 15:58 UTC on
  2026-12-08 by `fideus-labs-fabro[bot]`, so the helper has set and removed the label on
  GitHub in a live run, which `docs/limitations.md` still said it had not. Pull requests #54,
  #55 and #56 are open and have the label, from runs in flight.
- Those runs take their label off themselves, with the helper of their own sandbox. What the
  rename leaves behind is the repository's label `steward-in-progress`
  (`gh label delete steward-in-progress`, once no pull request has it) and the label on a
  pull request whose run failed, was cancelled, or ends in a sandbox of the rebuilt image.
- `tests/test-pr-steward.sh` names the label in every call and message it checks, so it holds
  the name: against the helper of the merge base 27 of its checks fail. `test-image.sh` does
  not run it; it is a host and CI test.
- The sandbox has no `fabro`. `scripts/fabro-version.sh install` puts the release CI uses
  into `~/.fabro/bin`, where `tests/validate-workflows.sh` looks.
