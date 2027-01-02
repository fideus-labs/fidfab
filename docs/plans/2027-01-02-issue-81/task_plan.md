# Takeoff commands that work in a shell of their own

## Goal

Close issue #81: `pr-steward-takeoff.md` sets `branch` and `tips` in the first command of step 1 and
uses them in later ones, which Claude Code runs in new shells. Without `tips`, the lookup of what
GitHub's branch had prints nothing and exits 0, so the person is not told which commits their forced
push brings back.

## Next Step

None: all phases are complete.

## Phases

### Phase 1: Tests that show the gap
- [x] Each command of the prompt runs without `branch` and `tips` in its environment, failing on the prompt as it is
**Status:** complete

### Phase 2: Close it
- [x] The first command keeps what GitHub's branch had in a file, and the lookup reads it
- [x] No command outside a block takes a variable
**Status:** complete

### Phase 3: Documentation and verification
- [x] AGENTS.md, `docs/testing.md`; components synced
- [x] Repository checks pass
**Status:** complete

## Acceptance criteria

- [x] The lookup for a rebased branch lists what a person took off GitHub's branch, in a shell where nothing is set.
- [x] It lists what the clone brought too, which `git log -g` leaves out.
- [x] Where the record is missing, it fails and says so; it does not print an empty list.
- [x] The two lists of commits in another form work in a shell where nothing is set.
- [x] No command in the prompt takes a variable that another one set.
- [x] Tests cover each of these.

## Decisions

| Decision | Reason |
| --- | --- |
| What GitHub's branch had goes into `.fidfab/reviews/takeoff-had`, not worked out again in the lookup | The entry before the oldest of the reflog is added in one place, and the lookup is on what the checks saw. |
| The lookup reads the file with `--stdin <`, not `$(cat …)` | The shell does not start git where the file is missing. With `$(cat …)`, git prints nothing and exits 0, which is the bug again. |
| `$(git branch --show-current)` in the command, `<branch>` where it is for the second worktree | Nothing to set, and nothing to forget. The second worktree is detached, so git names no branch there. |

## Not covered

- `fabro validate` was not run: the sandbox has no `fabro`. No `.fabro` or `workflow.toml` changed, and CI runs it.
- No agent has followed the changed prompt: the tests run its commands, each in a shell of its own.
