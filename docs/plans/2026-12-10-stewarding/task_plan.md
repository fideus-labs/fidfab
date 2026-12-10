# Task plan: call the label `stewarding`

## Goal

The label a run puts on its pull request while it is still at work on it is `stewarding`, not
`steward-in-progress`: in the helper that sets and removes it, in its tests, in the graphs'
stage titles and in the documentation.

## Current Phase

All phases complete

## Next Step

None; hand over to the reviews. What this sandbox could not do: build the image
(`docker/build.sh && tests/test-image.sh`; there is no Docker daemon) and set the new label on
a real pull request.

## Phases

### Phase 1: Survey
**Status:** complete

Find every place that names the label, read the helper, its tests and its documentation, and
look at what GitHub has under the old name.

### Phase 2: Rename
**Status:** complete

`docker/rootfs/usr/local/bin/fidfab-pr-label`, `components/pr-steward.fabro` and
`components/logical-commits.fabro` (then `scripts/sync-components.sh`), the permission comment
of the four `workflow.toml` files, `tests/test-pr-steward.sh` and the comments of
`tests/test-logical-commits.sh`.

### Phase 3: Document
**Status:** complete

README, `docs/workflows.md` (the section's heading and the links to it), `docs/testing.md`,
`docs/github-token.md`, `docs/limitations.md`, AGENTS.md; and what becomes of the old label.

### Phase 4: Verify
**Status:** complete

The checks AGENTS.md names for the changed files, and the changed tests against the helper as
it was, which they must fail.

## Acceptance criteria

- [x] `fidfab-pr-label add` creates and puts on the label `stewarding`, and `remove` takes `stewarding` off, in whatever case the pull request has it.
- [x] `tests/test-pr-steward.sh` holds the new name in every call the helper makes and every line it prints, and fails against the helper as it was.
- [x] The helper does not act on `steward-in-progress`: a pull request that has it gets `stewarding` beside it, and `remove` leaves it on. A test holds that.
- [x] Nothing in the repository names the old label, except the record of the plan that introduced it (`docs/plans/2026-12-07-steward-in-progress-label/`), this plan, and where the documentation and the test say what the label was called before.
- [x] The documentation names the new label, its links resolve, and it says what becomes of a pull request and a repository that have the old one.
- [x] The vendored component copies are in sync and the four `workflow.toml` files are still one text.
- [x] `tests/validate-workflows.sh`, `scripts/sync-components.sh --check`, `tests/test-pr-steward.sh`, `tests/test-logical-commits.sh`, `tests/test-workflow-toml.sh`, `tests/test-effort-levels.sh`, `tests/test-fork-state.sh` and `shellcheck -S warning` pass.

## Decisions Made

| Decision | Rationale |
|----------|-----------|
| A plain rename: the helper knows one name, the new one | The old helper is in the sandbox of every run that set the old label, and takes it off there. An alias for the old name would be needed only by a run that ends in a sandbox of a newer image than it began in, and would stay in the helper long after. The documentation says what to do then. |
| The helper does not rename the repository's `steward-in-progress` label to `stewarding` | A label is renamed for every pull request that has it. A run in flight with the older helper would then find no `steward-in-progress` on its pull request, report nothing to remove, and leave `stewarding` on for good. |
| Colour and description stay as they are | The task is the name. |
| The record of 2026-12-07 keeps the old name, directory included | It is what was done then; `docs/plans/` is a record, not documentation of the present. |
| Prose lines the shorter name left short are not wrapped again | A line changed for the name alone reads as the rename in the diff. |
| `docs/limitations.md` no longer says the label was never set or removed on GitHub | The sentence had to change for the name, and GitHub shows otherwise (`findings.md`). It now says what was seen under which name. |
| Fabro installed into `~/.fabro` of the sandbox with `scripts/fabro-version.sh install` | AGENTS.md requires `tests/validate-workflows.sh` after a change to a `.fabro` or a `workflow.toml`, and the script cannot finish without `fabro`. It is the release `.github/fabro-version` pins, checked against its SHA-256, as in CI. |

## Errors Encountered

None.

## Notes on the acceptance criteria

All met, with these limits on what was verified here:

- The helper ran against the stubbed `gh` of `tests/test-pr-steward.sh` only. Nothing was
  written to GitHub: no pull request has had `stewarding` set or removed yet.
- No image was built (no Docker daemon in the sandbox), so `tests/test-image.sh` did not run.
  The change does not touch the Dockerfile, which copies `docker/rootfs/` whole.
- Until the image is rebuilt, runs go on labelling `steward-in-progress`, this run's own pull
  request included.
