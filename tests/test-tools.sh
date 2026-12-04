#!/usr/bin/env bash
# Verify the base toolchain inside the fidfab image.
set -euo pipefail
fail=0
check() { if "$@" >/dev/null 2>&1; then echo "[tools] ok   $*"; else echo "[tools] FAIL $*"; fail=1; fi; }
# UBUNTU_VERSION mirrors the docker/build.sh override (the ubuntu image tag, so a release
# number or a codename); tests/test-image.sh passes it through.
check bash -c '. /etc/os-release && want="${UBUNTU_VERSION:-26.04}" && { [ "$VERSION_ID" = "$want" ] || [ "$VERSION_CODENAME" = "$want" ]; }'
check pixi --version
check rustc --version
check cargo --version
check cargo nextest --version
check sccache --version
check cargo llvm-cov --version
check cargo deny --version
check cargo audit --version
check wasm-pack --version
check bash -c '[ "$RUSTC_WRAPPER" = sccache ] && [ "$SCCACHE_CACHE_SIZE" = 25G ]'
# The build of the Rust tools is not in the image (3.2 GB of release build, 735 MB of
# registry): the Dockerfile builds them in a target dir of their own, removes it with the
# registry, and fails if the target dir the sandboxes share exists after the install. A
# generic image compiles nothing later, so that dir and the registry are still empty; a
# baked-in repository's warm build fills both with its own crates, the tools' among them
# when it is one of them or depends on one, so such an image has only the build's check.
check bash -c '[ "$CARGO_TARGET_DIR" = "$FIDFAB_CACHE/target" ]'
if [ ! -d "${FIDFAB_REPO:-/opt/fidfab/repo}/.git" ]; then
  check bash -c '[ -z "$(find "$CARGO_TARGET_DIR" "$CARGO_HOME/registry" -mindepth 1 -print -quit 2>/dev/null)" ]'
fi
check node --version
check vp --version
check uv --version
check serena --version
check ccc version
# The image is built for one target (docker/build.sh --nvidia or --cpu). nvidia has a torch
# built for CUDA under cocoindex-code and asks the NVIDIA container runtime for the host's
# GPUs. Under that runtime a GPU is in the container because the image asked, and that torch
# must reach it, which one built for a newer CUDA than the driver supports does not; the
# runtime has then set the variable to "void" (toolkit 1.20.2) for this test, the container's
# own process, but not for a process exec'd into it, as a Fabro stage is, which keeps "all":
# nvidia-smi, not the variable, says whether a GPU arrived. test-image.sh takes the
# runtime where the host has it and a GPU, and says so (FIDFAB_EXPECT_GPU), so that a GPU that
# did not arrive fails the check and does not skip it. cpu has the CPU-only torch and asks for
# no GPU.
ccc_python="$(uv tool dir)/cocoindex-code/bin/python"
if [ "${FIDFAB_TARGET:-}" = nvidia ]; then
  check "$ccc_python" -c 'import sys, torch; sys.exit(torch.version.cuda is None)'
  if [ -n "${FIDFAB_EXPECT_GPU:-}" ] || nvidia-smi -L >/dev/null 2>&1; then
    check "$ccc_python" -c 'import sys, torch; sys.exit(not torch.cuda.is_available())'
  else
    check test "${NVIDIA_VISIBLE_DEVICES:-}" = all
  fi
else
  check test "${FIDFAB_TARGET:-}" = cpu
  check "$ccc_python" -c 'import sys, torch; sys.exit(torch.version.cuda is not None)'
  check test -z "${NVIDIA_VISIBLE_DEVICES:-}"
fi
# fidfab-doctor says which target the image is.
check bash -c 'fidfab-doctor | grep -qx "target  *${FIDFAB_TARGET:?}"'
check gh --version
check docker --version
check docker buildx version
check docker compose version
# The Docker CE apt suite follows the base image release, so UBUNTU_VERSION overrides work.
check bash -c '. /etc/os-release && grep -Eq " ${VERSION_CODENAME} stable\$" /etc/apt/sources.list.d/docker.list'
check claude --version
check codex --version
check coderabbit --version
check claude-agent-acp --version
check codex-acp --version
check test -f "$HOME/.claude/skills/planning-with-files/SKILL.md"
check test -f "$HOME/.claude/skills/code-review/SKILL.md"
check test -f "$HOME/.claude/skills/security-audit/SKILL.md"
check test -f "$HOME/.agents/skills/planning-with-files/SKILL.md"
check test -f "$HOME/.claude/settings.json"
check test -f "$HOME/.codex/config.toml"
check grep -q serena "$HOME/.claude.json"
check grep -q cocoindex-code "$HOME/.codex/config.toml"
# Installing the ponytail plugin started Claude Code during the build; the machine and user ID
# that start wrote are not in the image. Checked before this test starts Claude Code itself.
check bash -c '! grep -Eq "machineID|userID" "$HOME/.claude.json"'
# The ponytail plugin is installed and enabled for Claude Code, with the review skill the
# simplify stage runs.
ponytail="$(claude plugin list --json 2>/dev/null | jq -r '.[] | select(.id == "ponytail@ponytail" and .enabled) | .installPath' || true)"
check test -f "$ponytail/skills/ponytail-review/SKILL.md"
# The image keeps ponytail's level off (PONYTAIL_DEFAULT_MODE): no hook the plugin registers
# adds to a stage's session or leaves state behind, while at a level the SessionStart hook puts
# the ponytail ruleset into every Claude session. The hooks are those of the files the plugin's
# plugin.json names and of hooks/hooks.json, which Claude Code reads unnamed; one line each,
# <event> <type> <command>. An event, hook type or module not known here fails, so that a
# release that adds one is read before the image takes it (PONYTAIL_REF in the Dockerfile).
ponytail_hook_files="$(cd "$ponytail" && { jq -r '.hooks // [] | if type == "array" then .[] else . end
    | if type == "string" then . else error("inline hooks") end' .claude-plugin/plugin.json || exit 1
  if [[ -f hooks/hooks.json ]]; then echo hooks/hooks.json; fi; } | sort -u)" || ponytail_hook_files=""
ponytail_hooks="$(cd "$ponytail" && xargs -r jq -r '.hooks | to_entries[] | .key as $e | .value[].hooks[]
  | [$e, .type, .command // ""] | @tsv' <<<"$ponytail_hook_files")" || ponytail_hooks=""
check test "$(cut -f1,2 <<<"$ponytail_hooks" | sort -u | tr '\t\n' ': ')" \
  = "SessionStart:command SubagentStart:command UserPromptSubmit:command "
# The one module (band/register.tsx) writes a row per turn to a ledger and to webhookUrl; the
# Dockerfile installs with ledger=false and sets no webhook.
check test "$(cd "$ponytail" && xargs -r jq -r '.modules // [] | .[]' <<<"$ponytail_hook_files" | sort -u | tr '\n' ' ')" \
  = "./band/register.tsx "
check test "$(jq -c '.pluginConfigs["ponytail@ponytail"].options' "$HOME/.claude/settings.json")" = '{"ledger":false}'
# ponytail_hook_output <level> <event>: runs every hook the plugin registers for the event as
# Claude Code would, with a stage's first prompt, in a scratch config directory (a level writes
# its state there); prints their output and the files they left, and fails if one fails.
ponytail_hook_output() {
  local dir event cmd rc=0
  dir="$(mktemp -d)"
  while IFS=$'\t' read -r event _ cmd; do
    [[ "$event" == "$2" ]] || continue
    (cd "$dir" && printf '{"hook_event_name":"%s","source":"startup","prompt":"Goal: add a stage","agent_type":"general-purpose"}' "$2" \
      | PONYTAIL_DEFAULT_MODE="$1" CLAUDE_CONFIG_DIR="$dir" CLAUDE_PLUGIN_ROOT="$ponytail" bash -c "$cmd") || rc=1
  done <<<"$ponytail_hooks"
  ls -A "$dir"; rm -rf "$dir"; return "$rc"
}
# The image itself sets the level off (ENV in the Dockerfile); the checks below then run the
# hooks at a level of their own choosing.
check test "${PONYTAIL_DEFAULT_MODE-unset}" = off
ponytail_hook_silent() { local out; out="$(ponytail_hook_output off "$1")" && [[ -z "$out" ]]; }
ponytail_hook_active() { local out; out="$(ponytail_hook_output full SessionStart)" && [[ "$out" == *"PONYTAIL MODE ACTIVE"* ]]; }
for event in SessionStart SubagentStart UserPromptSubmit; do check ponytail_hook_silent "$event"; done
check ponytail_hook_active
# Vite+ ships node/npm shims in its fallback-bin; the system Node must win.
check bash -c '[ "$(command -v node)" = /usr/bin/node ]'
# The build-time manifest is written by fidfab-doctor; every tool must be found.
check bash -c 'test -s /opt/fidfab/manifest.json && ! grep -q MISSING /opt/fidfab/manifest.json'
# GitHub's host keys are pinned so private target repos can be cloned over SSH.
check ssh-keygen -F github.com -f /etc/ssh/ssh_known_hosts
check ssh-keygen -F '[ssh.github.com]:443' -f /etc/ssh/ssh_known_hosts
# A baked clone must fetch with GITHUB_TOKEN at run time, so its origin is HTTPS
# on a host that serves git over HTTPS (ssh.github.com does not).
if [[ -d /opt/fidfab/repo/.git ]]; then
  check bash -c 'u="$(git -C /opt/fidfab/repo remote get-url origin)" && [[ $u == https://* && $u != https://ssh.github.com/* ]]'
fi
# With a Fabro stage's empty credential store in place, gh still answers for github.com
# (GIT_CONFIG_PARAMETERS in the Dockerfile), and for no other host. A stage has only
# GITHUB_TOKEN; gh would prefer a GH_TOKEN from the caller.
fabro_git='unset GH_TOKEN; export GITHUB_TOKEN=probe GIT_TERMINAL_PROMPT=0 GIT_CONFIG_COUNT=2 \
  GIT_CONFIG_KEY_0=credential.https://github.com.helper GIT_CONFIG_VALUE_0= \
  GIT_CONFIG_KEY_1=credential.https://github.com.helper GIT_CONFIG_VALUE_1="store --file=/nonexistent"'
check bash -c "$fabro_git"'; printf "url=https://github.com/o/r\n\n" | git credential fill | grep -qx password=probe'
check bash -c "$fabro_git"'; ! printf "url=https://example.com/o/r\n\n" | git credential fill'
# gh is fidfab's wrapper: in a Fabro stage it takes the renewed token from Fabro's credential
# store (percent-encoded there) over the GITHUB_TOKEN the stage started with, and elsewhere it
# keeps GITHUB_TOKEN.
check bash -c '[ "$(command -v gh)" = /usr/local/bin/gh ]'
tmp="$(mktemp -d)"; mkdir "$tmp/fabro-git-credentials.x"
git -C "$tmp" init -q && git -C "$tmp" remote add origin https://github.com/o/r.git
printf 'https://x-access-token:ghs%%5Ffresh@github.com/o/r.git\n' > "$tmp/fabro-git-credentials.x/store"
fabro_stage="cd $tmp && unset GH_TOKEN; export GITHUB_TOKEN=stale GIT_CONFIG_COUNT=3 \
  GIT_CONFIG_KEY_0=credential.https://github.com.useHttpPath GIT_CONFIG_VALUE_0=true \
  GIT_CONFIG_KEY_1=credential.https://github.com.helper GIT_CONFIG_VALUE_1= \
  GIT_CONFIG_KEY_2=credential.https://github.com.helper GIT_CONFIG_VALUE_2='store --file=$tmp/fabro-git-credentials.x/store'"
check bash -c "$fabro_stage"'; [ "$(gh auth token)" = ghs_fresh ]'
check bash -c "$fabro_stage"'; git remote set-url origin https://github.com/o/other.git; [ "$(gh auth token)" = stale ]'
# Another host's helper is never asked: gh would send its password to GitHub.
check bash -c "$fabro_stage"'; git remote set-url origin https://example.com/o/r.git
  git config credential.helper "!f() { echo username=u; echo password=other-host; }; f"; [ "$(gh auth token)" = stale ]'
check bash -c "cd $tmp"' && unset GH_TOKEN && [ "$(GITHUB_TOKEN=stale gh auth token)" = stale ]'
rm -rf "$tmp"
for s in fidfab-bootstrap fidfab-claude-acp fidfab-codex-acp fidfab-coderabbit fidfab-diff fidfab-pr-status fidfab-pr-reply fidfab-pr-wait fidfab-doctor fidfab-warm-cache fidfab-walls fidfab-state fidfab-review-loop; do check command -v "$s"; done
# pixi can create an environment offline-free (uses the warm cache if present)
tmp="$(mktemp -d)"; ( cd "$tmp" && pixi init -q . >/dev/null && pixi --version >/dev/null ) && echo "[tools] ok   pixi init" || { echo "[tools] FAIL pixi init"; fail=1; }
rm -rf "$tmp"
# A Rust checkout warmed by fidfab-warm-cache is served from sccache afterwards:
# rebuilding into an empty target dir must hit the cache for the library crate.
tmp="$(mktemp -d)"
( cd "$tmp" && export CARGO_TARGET_DIR="$tmp/target" \
  && cargo new -q --lib dep && cargo new -q app && cargo add -q --manifest-path app/Cargo.toml --path dep \
  && fidfab-warm-cache "$tmp/app" >/dev/null 2>&1 \
  && rm -rf "$tmp/target" && sccache --zero-stats >/dev/null && cargo build -q --manifest-path app/Cargo.toml \
  && sccache --show-stats | grep -Eq 'Cache hits +[1-9]' ) \
  && echo "[tools] ok   sccache warm cache" || { echo "[tools] FAIL sccache warm cache"; fail=1; }
rm -rf "$tmp"
fidfab-doctor || true
exit $fail
