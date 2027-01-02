# Progress

- 2027-01-02: Read the issue, `fidfab-pr-reply`, `fidfab-pr-status`, the steward's prompts, tests and
  documentation. Plan written.
- 2027-01-02: Tests for both ways of the issue in `tests/test-pr-steward.sh`: nine checks fail on the
  helper as it was, and all pass with the check in `problems`.
- 2027-01-02: Prompt, `docs/workflows.md`, `docs/testing.md`, AGENTS.md; components synced.
- 2027-01-02: `tests/test-pr-steward.sh` (913 pass), the parts of `tests/validate-workflows.sh` (each of its
  tests, and the rest with the pinned Fabro 0.457.0-nightly.0, side by side), the effort level, fork
  state, build, bootstrap, setup, review wrapper and Codex model tests, `sync-components.sh --check`,
  `shellcheck` and `node --check` pass. The image was not built: the sandbox has the `docker` command but no daemon; CI builds it.
- 2027-01-02: Codex review: the check now takes a hash of four to six characters where the text calls it a
  commit, and runs once the bundle of held commits is read, which alone has them in a fresh checkout.
- 2027-01-02: Claude review: four to six digits without a letter are looked up only after `commit`, in a link or
  after a verb that says a fix is there, and a tag or branch named like a hash is no commit.
- 2027-01-02: Codex review, second pass: in a list of commits every short hash is looked up, not the first
  alone.
- 2027-01-02: Claude review, second pass: a reply that says `Fixed in <hash>` is refused also where the checkout
  has no such commit (a mistyped hash, or a collected object), from seven characters with a letter on.
- 2027-01-02: CodeRabbit review, second pass: a number in a note between two commits of a list ("Fixed in
  `<id>` (2026 rows), `<id>`") is no longer looked up as a commit.
- 2027-01-02: Codex review, third pass: a list goes on past a note with parentheses of its own ("Fixed in
  `<id>` (parse()), `<id>`"), and `commit` before a later hash keeps what the words before the list say.
- 2027-01-02: Claude review, third pass: `Fixed in` a link to a commit, or `Fixed in: <hash>`, is refused like
  `Fixed in <hash>` where the checkout has no such commit, and a hash alone in the note after the last commit of
  a list counts as one of the list, as it did between two.
- 2027-01-02: CodeRabbit review, third pass: a comma in the query of a link in angle brackets
  (`<https://.../commit/<id>?files=a,<hash>>`) no longer makes the rest of the query a commit of the list.
- 2027-01-02: Codex review, fourth pass: a list goes on past several notes after one commit, such as a link's text and a
  note of its own ("Fixed in [this commit](.../commit/<id>) (parser) and `<id>`"), and the replies are refused where
  jq fails to read the hashes out of them, which passed as replies that name none.
- 2027-01-02: Claude review, fourth pass: a bulleted or numbered list after `Fixed in:` is read as one on a line, the
  ungated steward's prompt gives the form in which an unknown hash is found, and the reading of the hashes moved from
  the helper to `commits.jq`, with tests of its own.
- 2027-01-02: CodeRabbit review, fourth pass: the form the ungated steward's prompt gives for naming a fix asks for a
  letter in the hash, since one of digits alone reads like a date and is not refused when the checkout has no such commit.
- 2027-01-02: Codex review, fifth pass: in a bulleted list after `Fixed in:` a bullet can end in any text ("- `<id>`.",
  "- `<id>`: the parser") without hiding the commits of the bullets after it, and a link to a commit whose text is a
  hash counts with both, the text and the commit it goes to.
- 2027-01-02: CodeRabbit review, fifth pass: a hash before the words of a bulleted list ("Upstream: `<id>`", then
  `Fixed in:`) is no longer read as one of the list where a bullet ends in a comma.
- 2027-01-02: security review: a tag or branch named as the short hash of a commit no longer hides that commit from the
  check, which now looks a hash up among the objects alone.
- 2027-01-02: security audit: no finding; of its notes, a reply over 20000 characters, which is refused for its length,
  is no longer searched for hashes.
- 2027-01-02: Before the pull request: the tests `tests/validate-workflows.sh` runs before it needs `fabro`, the effort level,
  steward, fork state, build, bootstrap, setup, review wrapper and Codex model tests, `sync-components.sh --check`,
  `shellcheck` and `node --check` pass on the final code. Not run: `fabro validate` (no `fabro` in the sandbox; no `.fabro` or
  `workflow.toml` changed on the branch), the image build, and the tests `test-image.sh` runs in the image.
- 2027-01-02: CodeRabbit on the pull request: a hash git fails to look up now refuses the queue, where it passed for one the
  checkout does not know; `docs/workflows.md` no longer says that replies need no edit once a person took the commits off.
