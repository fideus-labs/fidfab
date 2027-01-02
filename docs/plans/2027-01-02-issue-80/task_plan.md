# Resolve no review thread for a commit the branch has lost

## Goal

Close issue #80: with `steward_gate=false`, `fidfab-pr-reply` posts a queued `Fixed in <commit>` and
resolves its thread although a person has dropped that commit from the sandbox's branch, so GitHub
never gets it.

## Next Step

None: all phases are complete.

## Phases

### Phase 1: Tests that show the gap
- [x] Both ways of the issue (a takeoff cut short, a commit dropped without one), failing on the helper as it is
**Status:** complete

### Phase 2: Close it
- [x] `fidfab-pr-reply` refuses a reply that resolves its thread and names a commit the branch lacks
- [x] `pr-steward.md` has the steward correct such a reply rather than keep it as it is
**Status:** complete

### Phase 3: Documentation and verification
- [x] `docs/workflows.md`, `docs/testing.md`, AGENTS.md; components synced
- [x] Repository checks pass
**Status:** complete

## Acceptance criteria

- [x] In both ways of the issue nothing is resolved or posted, and the helper names the reply and the commit.
- [x] A reply that names a commit of the branch, in full or abbreviated, is posted as before, and so
      is one with `"resolve": false` whatever it names, and one with a number that is no commit.
- [x] A reply that resolves its thread as `Fixed in <hash>` is refused where the checkout has no such commit.
- [x] The preview of a gated run shows the same refusal.
- [x] The ungated steward's prompt says what to do with an earlier reply whose fix is gone.
- [x] Tests cover each of these.

## Decisions

| Decision | Reason |
| --- | --- |
| The check is among the helper's `problems`, against HEAD and before the push | The push makes `origin/<branch>` what HEAD is, or posts nothing, so the answer is the one a check after it would give. Here the preview shows it too, and it exits 3, which the publish node routes to the preview. |
| `fidfab-pr-status` still puts the earlier replies back | Right while the refused commit is on the branch, and the check covers the rest. |
| The branch, not any branch of GitHub's, is what counts | A commit moved to another branch is no fix of this pull request. A reply that cites one as evidence has to do so without its hash, as the refusal says. |
| The whole queue is refused, as for any other bad entry | One path for the preview and the publish; the steward corrects the reply and runs the helper again. |

## Not covered

- A reply that says "fixed" and names no commit: the helper cannot tell, so the prompt has the steward
  check that the branch still has the fix.
- A hash the checkout has no commit for, where the text does not say that the fix is in it (`commit <hash>`,
  a link without `fixed in` right before it, or other words between, as in `Fixed in both <hash> and <hash>`:
  the prompt gives the steward the form that is checked), or that is shorter than seven characters or digits alone:
  it may be another repository's, a word or a number.
- No agent has followed the changed prompt: the tests check its words, and the helper against a stubbed
  `gh` and a local repository that stands in for GitHub.
