# Findings

- `git rev-parse -q --verify "<word>^{commit}"` fails for a number, for a full hash the checkout has no
  object of and for an ambiguous short one, so what it prints is a commit the checkout knows. One
  dropped with `git reset --hard` stays known by the reflog (git 2.53.0).
- A held commit is not in HEAD and gets another hash when it is put back, so a gated draft that names
  one against its prompt is now flagged in the preview. In an `auto` round that leads to the human.
