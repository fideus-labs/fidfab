# PR steward: revise the drafted replies

The human reviewed your drafted replies in `.fidfab/reviews/steward-replies.json` and the
unpushed commits (`git log @{u}..HEAD`), and asked for changes. Their feedback is in
`.fidfab/reviews/steward-feedback.md`. It comes from the operator, so it takes precedence
over the review comments and over your draft. Apply it: edit, add or drop replies, and amend,
add or drop the unpushed commits. Only the commits `git log @{u}..HEAD` lists are unpushed
(an earlier publish may have pushed the rest); rewrite only those, and change anything already
pushed with a new commit, so the plain `git push` that publishes them still succeeds. Amending or
dropping a commit gives each one after it a new hash, and amending gives the commit itself one:
make every reply that names one of them name it as `git log @{u}..HEAD` now shows it. No reply
may name a commit you dropped, even where that leaves `git log @{u}..HEAD` empty: say what became
of its fix instead. Then check that the fix of each thread a reply resolves is still on the
branch: where it is not, set `"resolve"` to `false` for that thread unless its reply shows with
evidence that the thread's point does not hold. The screened threads are still in `.fidfab/reviews/pr-status.md`.

{% include "partials/steward-replies.md" %}

{% include "partials/workspace.md" %}
