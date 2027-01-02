# Findings

- `git log $tips --not origin/<branch>` with `tips` empty has only a negative revision: git prints
  nothing and exits 0. `$(cat <missing file>)` in its place does the same, after cat's error. With
  `--stdin < <missing file>` the shell reports the file, exits 1 and does not start git (git 2.53.0).
- `--stdin` takes one revision a line, so the file is written with `printf '%s\n' $tips`. `--not` comes
  after `--stdin`, so it does not apply to what is read.
- In the detached second worktree of step 3, `git branch --show-current` prints nothing and `.fidfab/` is
  not there, so the commands for it name the branch as `<branch>`.
