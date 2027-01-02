# Progress

- 2027-01-02: read the issue, the prompt and its tests; reproduced both cases (git 2.53.0). No other
  prompt uses a variable set in another command. `tests/test-pr-steward.sh` passes before the change.
- Tests changed first: 13 checks of `tests/test-pr-steward.sh` failed on the prompt as it was, every
  one a command that took `branch` or `tips` from the environment, or a new check of this.
- Prompt changed, components synced, AGENTS.md and `docs/testing.md` updated. `docs/workflows.md` stays:
  its lookup sets both variables itself.
- The coverage stage added a check of the variables the blocks leave to the agent. All 1123 checks of `tests/test-pr-steward.sh` pass, as do the other tests `validate-workflows.sh` runs,
  `test-effort-levels.sh`, `sync-components.sh --check` and `shellcheck -S warning`.
- The Codex review found that a failed write of `takeoff-had` went unsaid, and the lookup then read what
  was there. The first command now says `STOP:` and ends there; a failed write of `takeoff-tip` is said too.
- The second pass of the review loop and the security review had no findings. The personal-data audit
  noted that the lookup prints subjects, and the steward log goes to GitHub with the run's notes: the
  prompt now says to name commits by hash alone there and in the summary too, and a check pins it.
- Before the commit: all 1126 checks of `tests/test-pr-steward.sh` pass, as do the other checks above.
  `fabro validate` and the image tests were not run.
