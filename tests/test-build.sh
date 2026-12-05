#!/usr/bin/env bash
# test-build.sh — host-side check that docker/build.sh passes the host's claude / codex
# version to the build as a floor (">=<version>") unless the version is set by hand, and
# that the Dockerfile quotes the specs that receive it, that PONYTAIL_REF, the skills' refs and
# SKILLS_CLI_VERSION reach the build when set, that the Dockerfile pins each ref to a full
# commit and the skills CLI to a release, that its skills step runs the release
# SKILLS_CLI_VERSION names and fails unless
# the CLI installed each skill from the directory and the commit its ref names, that a host
# git URL rewrite reaches the build only when it is safe to, and that
# the target is the one asked for or else the one the host's NVIDIA driver calls for, that
# --nvidia without a driver warns, and that an nvidia build says whether Fabro's sandboxes
# get the GPUs; and that tests/test-image.sh runs an nvidia image under the NVIDIA runtime,
# expecting a GPU, only where the host lists one. Stubs docker, claude, codex and nvidia-smi.
set -euo pipefail
cd "$(dirname "$0")/.."

tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"
# `docker build` logs its claude / codex version build args; `docker info` answers with
# Docker's default runtime, or fails when HOST_runtime is fail, or with the runtimes Docker
# has (HOST_runtimes). For test-image.sh, `docker image inspect` answers for an image of
# target IMAGE_target and `docker run` logs its arguments.
cat > "$tmp/bin/docker" <<'STUB'
#!/usr/bin/env bash
if [[ "$1" == info ]]; then
  [[ "${HOST_runtime:-}" != fail ]] || exit 1
  if [[ "$*" == *.Runtimes* ]]; then echo "${HOST_runtimes:-io.containerd.runc.v2 runc}"; else echo "${HOST_runtime:-runc}"; fi
  exit
fi
if [[ "$1" == image ]]; then echo "[PATH=/usr/bin FIDFAB_TARGET=${IMAGE_target:?}]"; exit; fi
if [[ "$1" == run ]]; then printf '%s\n' "$@" > "$FIDFAB_TEST_LOG.run"; exit; fi
printf '%s\n' "$@" | grep -E '^(CLAUDE_CODE|CODEX)_VERSION=' | tr '\n' ' ' > "$FIDFAB_TEST_LOG"
printf '%s\n' "$@" > "$FIDFAB_TEST_LOG.all"
STUB
printf '#!/usr/bin/env bash\necho "${HOST_claude:?}"\n' > "$tmp/bin/claude"
printf '#!/usr/bin/env bash\necho "${HOST_codex:?}"\n'  > "$tmp/bin/codex"
# Without HOST_nvidia it fails as on a host without the driver, whatever this host has;
# `-L` lists HOST_gpus, or fails as nvidia-smi does where it finds no GPU.
cat > "$tmp/bin/nvidia-smi" <<'STUB'
#!/usr/bin/env bash
if [[ "${1:-}" == -L ]]; then [[ -n "${HOST_gpus:-}" ]] || { echo "No devices were found"; exit 6; }; echo "$HOST_gpus"; exit; fi
echo "${HOST_nvidia:?}"
STUB
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH" FIDFAB_TEST_LOG="$tmp/calls"
unset CLAUDE_CODE_VERSION CODEX_VERSION SKILLS_CLI_VERSION PONYTAIL_REF PLANNING_WITH_FILES_REF CODERABBIT_SKILLS_REF CLOUDFLARE_SECURITY_AUDIT_REF HOST_nvidia HOST_runtime HOST_runtimes HOST_gpus IMAGE_target
export HOST_claude="2.1.325 (Claude Code)" HOST_codex="codex-cli 0.154.0"

fail=0
check() { # name, expected version build args
  if [[ "$(cat "$FIDFAB_TEST_LOG")" == "$2" ]]; then echo "ok   $1"; else echo "FAIL $1: $(cat "$FIDFAB_TEST_LOG")"; fail=1; fi
}

docker/build.sh >/dev/null
check "host versions -> passed as floors" "CLAUDE_CODE_VERSION=>=2.1.325 CODEX_VERSION=>=0.154.0 "

CLAUDE_CODE_VERSION=latest docker/build.sh >/dev/null
check "explicit CLAUDE_CODE_VERSION wins" "CLAUDE_CODE_VERSION=latest CODEX_VERSION=>=0.154.0 "

HOST_claude="" docker/build.sh >/dev/null
check "host claude prints no version -> no floor for it" "CODEX_VERSION=>=0.154.0 "

# The refs of the ponytail plugin and of the three skills are pinned in the Dockerfile, and
# the skills CLI is its default; an override reaches the build.
ref_check() { # name, variable, its expected build arg or "" for none
  local got; got="$(grep -E "^$2=" "$FIDFAB_TEST_LOG.all" || true)"
  if [[ "$got" == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1: ${got:-no $2}"; fail=1; fi
}
skill_refs=(PLANNING_WITH_FILES_REF CODERABBIT_SKILLS_REF CLOUDFLARE_SECURITY_AUDIT_REF)
docker/build.sh >/dev/null
for var in PONYTAIL_REF "${skill_refs[@]}"; do ref_check "no $var -> the Dockerfile's pin" "$var" ""; done
ref_check "no SKILLS_CLI_VERSION -> the Dockerfile's" SKILLS_CLI_VERSION ""
SKILLS_CLI_VERSION=1.10.1 docker/build.sh >/dev/null
ref_check "SKILLS_CLI_VERSION -> passed to the build" SKILLS_CLI_VERSION "SKILLS_CLI_VERSION=1.10.1"
PONYTAIL_REF='DietrichGebert/ponytail#v5.3.3' docker/build.sh >/dev/null
ref_check "PONYTAIL_REF -> passed to the build" PONYTAIL_REF "PONYTAIL_REF=DietrichGebert/ponytail#v5.3.3"
other_commit=cccccccccccccccccccccccccccccccccccccccc
for var in "${skill_refs[@]}"; do
  env "$var=OWNER/REPO/DIR#$other_commit" docker/build.sh >/dev/null
  ref_check "$var -> passed to the build" "$var" "$var=OWNER/REPO/DIR#$other_commit"
done

# The target is --nvidia or --cpu, or else nvidia where nvidia-smi reports a driver. The
# nvidia target takes the driver version along, for a torch that driver supports; without
# one (only --nvidia gets there) the build warns on stderr that the torch may find no GPU.
target_check() { # name, expected target build args, build.sh arguments...
  local name="$1" want="$2" got; shift 2
  docker/build.sh "$@" >/dev/null 2>"$tmp/err"
  got="$(grep -E '^(FIDFAB_TARGET|NVIDIA_DRIVER_VERSION)=' "$FIDFAB_TEST_LOG.all" | tr '\n' ' ')"
  if [[ "$got" == "$want" ]]; then echo "ok   $name"; else echo "FAIL $name: $got $(cat "$tmp/err")"; fail=1; fi
}
warn_check() { # name, yes when the last target_check build warned of no driver, else no
  local got=no; if grep -q "^warning: --nvidia, but nvidia-smi reports no driver" "$tmp/err"; then got=yes; fi
  if [[ "$got" == "$2" ]]; then echo "ok   $1"; else echo "FAIL $1: stderr: $(cat "$tmp/err")"; fail=1; fi
}
target_check "no NVIDIA driver -> cpu" "FIDFAB_TARGET=cpu "
warn_check "no NVIDIA driver, cpu -> no warning" no
target_check "no NVIDIA driver, --nvidia -> nvidia with PyPI's torch" "FIDFAB_TARGET=nvidia " --nvidia
warn_check "no NVIDIA driver, --nvidia -> a warning that torch may find no GPU" yes
HOST_nvidia="NVIDIA-SMI has failed because it couldn't communicate with the NVIDIA driver." \
  target_check "nvidia-smi fails on stdout -> cpu" "FIDFAB_TARGET=cpu "
HOST_nvidia="NVIDIA-SMI has failed because it couldn't communicate with the NVIDIA driver." \
  target_check "nvidia-smi fails on stdout, --nvidia -> nvidia with PyPI's torch" "FIDFAB_TARGET=nvidia " --nvidia
warn_check "nvidia-smi fails on stdout, --nvidia -> a warning" yes
export HOST_nvidia=$'550.163.01\n550.163.01'
target_check "NVIDIA driver, two GPUs -> nvidia for that driver" "FIDFAB_TARGET=nvidia NVIDIA_DRIVER_VERSION=550.163.01 "
target_check "NVIDIA driver, --nvidia -> nvidia for that driver" "FIDFAB_TARGET=nvidia NVIDIA_DRIVER_VERSION=550.163.01 " --nvidia
warn_check "NVIDIA driver, --nvidia -> no warning" no
target_check "NVIDIA driver, --cpu -> cpu" "FIDFAB_TARGET=cpu " --cpu
target_check "target after the repository arguments" "FIDFAB_TARGET=cpu " "" main fidfab:named --cpu
if grep -qx fidfab:named "$FIDFAB_TEST_LOG.all"; then echo "ok   a target option is not a positional argument"; else echo "FAIL the image tag was lost: $(tr '\n' ' ' < "$FIDFAB_TEST_LOG.all")"; fail=1; fi
: > "$FIDFAB_TEST_LOG.all"
if docker/build.sh --gpu >/dev/null 2>&1 || [[ -s "$FIDFAB_TEST_LOG.all" ]]; then echo "FAIL an unknown option reached docker build"; fail=1; else echo "ok   an unknown option is refused"; fi

# A sandbox has the GPUs only where the NVIDIA runtime is Docker's default, so an nvidia
# build ends by saying whether it is, with the commands that make it so when it is not. The
# host has the driver here, as one with that runtime does.
note_check() { # name, text the output has, text it does not have, build.sh arguments...
  local name="$1" has="$2" lacks="$3" out; shift 3
  out="$(docker/build.sh "$@" 2>/dev/null)"
  if [[ "$out" == *"$has"* && "$out" != *"$lacks"* ]]; then echo "ok   $name"; else echo "FAIL $name: $out"; fail=1; fi
}
note_check "nvidia image, Docker's default runtime runc -> how to make nvidia the default" \
  "sudo nvidia-ctk runtime configure --runtime=docker --set-as-default" "get this host's GPUs" --nvidia
note_check "nvidia image, default runtime runc -> Docker Desktop is told to build --cpu" \
  "Docker Desktop's daemon does not take these commands: build with --cpu there." "get this host's GPUs" --nvidia
HOST_runtime=nvidia note_check "nvidia image, default runtime nvidia -> sandboxes get the GPUs" \
  "get this host's GPUs" "sudo" --nvidia
HOST_runtime=fail note_check "nvidia image, docker info fails -> runtime unknown, how to fix" \
  "which is unknown here" "get this host's GPUs" --nvidia
note_check "cpu image -> nothing about GPUs" "Built " "GPU" --cpu
unset HOST_nvidia
# The NVIDIA runtime as the default where nvidia-smi reports no driver cannot hand over a
# GPU, so Docker cannot create a container of the nvidia image (docs/setup.md, step 4).
HOST_runtime=nvidia note_check "nvidia image, default runtime nvidia, no driver -> no sandbox starts" \
  "Docker cannot create a container of this image" "get this host's GPUs" --nvidia

# test-image.sh runs an nvidia image under the NVIDIA runtime, and tells test-tools.sh to
# expect a GPU, only where Docker has that runtime and nvidia-smi lists a GPU: the runtime
# cannot create the container of an image that asks for a GPU on a host that has none.
image_check() { # name, gpu (NVIDIA runtime, a GPU expected) or default (neither)
  local args got=other
  : > "$FIDFAB_TEST_LOG.run"
  tests/test-image.sh fidfab:latest tools >/dev/null
  args=" $(tr '\n' ' ' < "$FIDFAB_TEST_LOG.run")"
  if [[ "$args" == *" --runtime nvidia -e FIDFAB_EXPECT_GPU=1 "* ]]; then got=gpu
  elif [[ "$args" == " run "* && "$args" != *--runtime* && "$args" != *FIDFAB_EXPECT_GPU* ]]; then got=default; fi
  if [[ "$got" == "$2" ]]; then echo "ok   $1"; else echo "FAIL $1: docker$args"; fail=1; fi
}
export HOST_runtimes="io.containerd.runc.v2 nvidia runc" HOST_gpus="GPU 0: NVIDIA RTX A4000 (UUID: GPU-0)"
IMAGE_target=nvidia image_check "test-image: nvidia image, NVIDIA runtime and a GPU -> that runtime, a GPU expected" gpu
IMAGE_target=nvidia HOST_gpus="" image_check "test-image: nvidia image, NVIDIA runtime, no GPU -> the default runtime, on the CPU" default
IMAGE_target=nvidia HOST_runtimes="io.containerd.runc.v2 runc" image_check "test-image: nvidia image, a GPU, no NVIDIA runtime -> the default runtime" default
IMAGE_target=nvidia HOST_runtimes="io.containerd.runc.v2 nvidia-cdi nvidia-legacy runc" image_check "test-image: nvidia image, a GPU, only nvidia-cdi and nvidia-legacy -> the default runtime" default
IMAGE_target=cpu image_check "test-image: cpu image -> the default runtime" default
unset HOST_runtimes HOST_gpus

# A host insteadOf rewrite of the URL reaches the build only when the rewritten URL is plain
# HTTPS and reads anonymously; otherwise the SSH URL and the ssh-agent are kept. The git stub
# answers the anonymous probe (which must not see the rewrite config) and is git otherwise.
real_git="$(command -v git)"
cat > "$tmp/bin/git" <<STUB
#!/usr/bin/env bash
if [[ "\$*" != *--get-url* && "\$*" == *"ls-remote -- "* ]]; then
  [[ -z "\${GIT_CONFIG_COUNT:-}\${NETRC:-}" && "\$HOME" == /dev/null && "\$PWD" == / && "\$*" == *" https://readable.test/OWNER/REPO HEAD" ]]; exit
fi
exec "$real_git" "\$@"
STUB
chmod +x "$tmp/bin/git"
repo_check() { # name, insteadOf base, expected TARGET_REPO_URL, ssh forwarded (yes/no)
  local out ssh=no
  out="$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_COUNT=1 \
    GIT_CONFIG_KEY_0="url.$2.insteadOf" GIT_CONFIG_VALUE_0=git@github.com: SSH_AUTH_SOCK=/x NETRC="$tmp/netrc" \
    docker/build.sh git@github.com:OWNER/REPO 2>&1)"
  if grep -qx -- --ssh "$FIDFAB_TEST_LOG.all"; then ssh=yes; fi
  if grep -qxF "TARGET_REPO_URL=$3" "$FIDFAB_TEST_LOG.all" && [[ "$ssh" == "$4" && "$out" != *s3cret* ]]; then
    echo "ok   $1"; else echo "FAIL $1: $(tr '\n' ' ' < "$FIDFAB_TEST_LOG.all")"; fail=1
  fi
}
ssh_url=git@github.com:OWNER/REPO
repo_check "readable HTTPS rewrite -> cloned without the agent" https://readable.test/ https://readable.test/OWNER/REPO no
repo_check "unreadable rewrite -> SSH clone with the agent" https://unreadable.test/ "$ssh_url" yes
repo_check "rewrite with credentials -> SSH clone, nothing printed" https://u:s3cret@readable.test/ "$ssh_url" yes
repo_check "helper-form rewrite with credentials -> SSH clone" https::https://u:s3cret@readable.test/ "$ssh_url" yes
repo_check "rewrite to a host path -> SSH clone with the agent" "file://$tmp/" "$ssh_url" yes

# Unquoted, the shell reads the ">" of a floor as a redirection and npm installs latest.
for spec in '"@anthropic-ai/claude-code@${CLAUDE_CODE_VERSION}"' '"@openai/codex@${CODEX_VERSION}"'; do
  if grep -qF "$spec" docker/Dockerfile; then echo "ok   Dockerfile quotes $spec"; else echo "FAIL Dockerfile does not quote $spec"; fail=1; fi
done

# build.sh names the target's stage with FIDFAB_TARGET and hands the nvidia stage the driver
# version: the Dockerfile has a stage for each target build.sh takes and builds the one named.
# Checked here because CI builds no image.
for want in 'FROM base AS target-nvidia' 'FROM base AS target-cpu' 'FROM target-${FIDFAB_TARGET}'; do
  if grep -qxF "$want" docker/Dockerfile; then echo "ok   Dockerfile has $want"; else echo "FAIL Dockerfile lacks $want"; fail=1; fi
done
# The nvidia stage's install step, run with a stubbed uv. With a driver version, uv pip compile
# resolves torch for it (UV_CUDA_DRIVER_VERSION) and uv tool install gets the backend that
# torch names: uv tool install would read the driver from the builder's kernel, which has none
# under WSL2 or Docker Desktop. A torch resolved +cpu (a driver older than every CUDA build uv
# knows) fails the step before the install; a CPU-only torch installed fails it after.
awk '/^FROM base AS target-nvidia$/{f=1} f&&/^RUN /{r=1} r{print} r&&!/\\$/{exit}' docker/Dockerfile \
  | sed 's/^RUN //' > "$tmp/nvidia-step"
mkdir -p "$tmp/uv/bin" "$tmp/uv/tools/cocoindex-code/bin"
cat > "$tmp/uv/bin/uv" <<'STUB'
#!/usr/bin/env bash
case "$1 $2" in
  "pip compile")
    case "${UV_CUDA_DRIVER_VERSION:-}" in
      550.163.01) torch=2.13.0+cu129 ;; 450.80.02) torch=2.7.1+cu118 ;; *) torch=2.15.0+cpu ;;
    esac
    printf 'filelock==3.20.0\ntorch==%s\ntriton==3.5.0\n' "$torch" ;;
  "tool install") shift 2; echo "$*" > "$FIDFAB_TEST_LOG.uv" ;;
  "tool dir") echo "${0%/bin/uv}/tools" ;;
  *) exit 2 ;;
esac
STUB
printf '#!/usr/bin/env bash\n[[ "${STEP_torch:-}" == cuda ]]\n' > "$tmp/uv/tools/cocoindex-code/bin/python"
printf '#!/usr/bin/env bash\n' > "$tmp/uv/bin/ln"
chmod +x "$tmp/uv/bin/"* "$tmp/uv/tools/cocoindex-code/bin/python"
# The step runs on the host, so its PATH holds the stubs and only the real commands it needs:
# a command added to the step fails here until it has a stub.
ln -s "$(command -v bash)" "$tmp/uv/bin/bash"
ln -s "$(command -v sed)" "$tmp/uv/bin/sed"
step_check() { # name, driver, torch installed (cuda or cpu), expected exit, expected uv tool install args
  local status=0 got
  rm -f "$FIDFAB_TEST_LOG.uv"
  NVIDIA_DRIVER_VERSION="$2" STEP_torch="$3" PATH="$tmp/uv/bin" \
    "$tmp/uv/bin/bash" -o pipefail -c "$(cat "$tmp/nvidia-step")" >/dev/null 2>"$tmp/step.err" || status=$?
  got="$(cat "$FIDFAB_TEST_LOG.uv" 2>/dev/null || echo "no install")"
  if [[ "$status" == "$4" && "$got" == "$5" ]]; then echo "ok   nvidia step: $1"
  else echo "FAIL nvidia step: $1: exit $status, uv tool install: $got; $(cat "$tmp/step.err")"; fail=1; fi
}
step_check "driver 550 -> torch for CUDA 12.9" 550.163.01 cuda 0 "--torch-backend cu129 cocoindex-code[full]"
step_check "driver 450 -> torch for CUDA 11.8" 450.80.02 cuda 0 "--torch-backend cu118 cocoindex-code[full]"
step_check "driver too old -> fails before the install" 418.39 cuda 1 "no install"
if grep -qF 'for driver 418.39' "$tmp/step.err"; then echo "ok   nvidia step: driver too old -> names the driver"
else echo "FAIL nvidia step: driver too old -> error does not name the driver: $(cat "$tmp/step.err")"; fail=1; fi
step_check "no driver -> PyPI's torch" "" cuda 0 "cocoindex-code[full]"
step_check "CPU-only torch installed -> fails" "" cpu 1 "cocoindex-code[full]"

# The skills and the ponytail plugin bring code that a stage runs (hooks, scripts), so the
# Dockerfile installs each from a full commit: a branch or a tag can move.
for var in "${skill_refs[@]}" PONYTAIL_REF; do
  if grep -qE "^ARG $var=\"[^\"#]+#[0-9a-f]{40}\"\$" docker/Dockerfile; then echo "ok   Dockerfile pins $var to a commit"
  else echo "FAIL Dockerfile does not pin $var to a full commit"; fail=1; fi
done
# The skills CLI fetches the skills and writes the lock file the step checks them against, so
# the Dockerfile pins it to a release too.
if grep -qE '^ARG SKILLS_CLI_VERSION=[0-9]+\.[0-9]+\.[0-9]+$' docker/Dockerfile; then echo "ok   Dockerfile pins SKILLS_CLI_VERSION to a release"
else echo "FAIL Dockerfile does not pin SKILLS_CLI_VERSION to a release: $(grep '^ARG SKILLS_CLI_VERSION' docker/Dockerfile)"; fail=1; fi
# The skills step, run with a stubbed npx, which takes no release of the skills CLI but the one
# SKILLS_CLI_VERSION names (the Dockerfile's default unless a case gives one; unquoted, a range
# with a space would reach npx as two arguments).
# The CLI records the repository, the SKILL.md and the commit it copied a skill from, and the
# step fails unless they make up the skill's ref: for a CLI that does not take the ref's
# commit or its directory, or installs nothing, and for a ref that names a branch, a tag or no
# commit, all of which install whatever the name points at that day, or no directory, where
# the CLI chooses among the repository's skills of that name (planning-with-files has
# thirteen).
awk '/^ARG CLOUDFLARE_SECURITY_AUDIT_REF=/{f=1} f&&/^RUN /{r=1} r{print} r&&!/\\$/{exit}' docker/Dockerfile \
  | sed 's/^RUN //' > "$tmp/skills-step"
mkdir -p "$tmp/skills/bin" "$tmp/skills/home/.agents"
# npx -y skills@<SKILLS_CLI_VERSION> add OWNER/REPO[/DIR][#REF] --skill <name> ...: writes the
# lock entry the CLI writes. Its commit is the ref's when that is a full one and the CLI takes
# refs (STEP_cli is not ignores-ref), else the head of the default branch; its SKILL.md is the
# one in DIR when the ref names it and the CLI takes it (STEP_cli is not ignores-dir), else
# that of another skill of the name, as a CLI with another search order than 1.10.1's would
# take. A CLI that skips a skill (STEP_cli=skips-<name>) exits 0 and writes nothing for it.
cat > "$tmp/skills/bin/npx" <<'STUB'
#!/usr/bin/env bash
[[ "$1 $2 $3 $5" == "-y skills@${SKILLS_CLI_VERSION:?} add --skill" && "$4" =~ ^([^/#]+/[^/#]+)(/([^#]+))?(#(.*))?$ ]] || exit 2
[[ "${STEP_cli:-}" != "skips-$6" ]] || exit 0
repo="${BASH_REMATCH[1]}" dir="${BASH_REMATCH[3]}" commit="${BASH_REMATCH[5]}"
[[ -n "$dir" && "${STEP_cli:-}" != ignores-dir ]] || dir=".codex/skills/$6"
[[ "$commit" =~ ^[0-9a-f]{40}$ && "${STEP_cli:-}" != ignores-ref ]] || commit=dddddddddddddddddddddddddddddddddddddddd
lock="$(jq --arg skill "$6" --arg repo "$repo" --arg path "$dir/SKILL.md" --arg commit "$commit" \
  '.skills[$skill] = {source: $repo, skillPath: $path, commit: $commit}' "$HOME/.agents/.skill-lock.json")" \
  && printf '%s\n' "$lock" > "$HOME/.agents/.skill-lock.json"
STUB
printf '#!/usr/bin/env bash\n' > "$tmp/skills/bin/npm"
chmod +x "$tmp/skills/bin/"*
# As for the nvidia step, the PATH holds the stubs and only the real commands the step needs.
ln -s "$(command -v bash)" "$tmp/skills/bin/bash"
ln -s "$(command -v jq)" "$tmp/skills/bin/jq"
mapfile -t pins < <(sed -n -e 's/^ARG \([A-Z_]*_REF\)="\(.*#.*\)"$/\1=\2/p' -e 's/^ARG \(SKILLS_CLI_VERSION=.*\)$/\1/p' docker/Dockerfile)
skills_step_check() { # name, expected exit, text the step's stderr has or "" for none at all, VAR=value over the Dockerfile's...
  local name="$1" want="$2" has="$3" status=0 err; shift 3
  echo '{"skills":{}}' > "$tmp/skills/home/.agents/.skill-lock.json"
  env "${pins[@]}" "$@" HOME="$tmp/skills/home" PATH="$tmp/skills/bin" \
    "$tmp/skills/bin/bash" -o pipefail -c "$(cat "$tmp/skills-step")" >/dev/null 2>"$tmp/step.err" || status=$?
  err="$(cat "$tmp/step.err")"
  if [[ "$status" == "$want" && "$err" == *"$has"* && ( -n "$has" || -z "$err" ) ]]; then echo "ok   skills step: $name"
  else echo "FAIL skills step: $name: exit $status; $err"; fail=1; fi
}
skills_step_check "the Dockerfile's pins -> installed from those directories and commits" 0 ""
if [[ "$(jq -r '.skills | keys | join(" ")' "$tmp/skills/home/.agents/.skill-lock.json")" == "code-review planning-with-files security-audit" ]]; then
  echo "ok   skills step: installs the three skills"; else echo "FAIL skills step: installed $(cat "$tmp/skills/home/.agents/.skill-lock.json")"; fail=1; fi
skills_step_check "a SKILLS_CLI_VERSION range -> npx runs it, quoted" 0 "" 'SKILLS_CLI_VERSION=>=1.10.1 <2'
skills_step_check "a CLI that ignores the ref -> fails, naming the commit it installed" 1 "skills/code-review#dddddddd" STEP_cli=ignores-ref
skills_step_check "a CLI that ignores the directory -> fails, naming the one it installed" 1 \
  "planning-with-files OthmanAdi/planning-with-files/.codex/skills/planning-with-files#" STEP_cli=ignores-dir
skills_step_check "a CLI that installs no security-audit -> fails, naming it" 1 "security-audit not installed" \
  STEP_cli=skips-security-audit
skills_step_check "a ref that names a tag -> fails, naming the ref" 1 "skills/planning-with-files#v3.29.4" \
  PLANNING_WITH_FILES_REF='OthmanAdi/planning-with-files/skills/planning-with-files#v3.29.4'
skills_step_check "a ref without a commit -> fails, naming the ref" 1 $'security-audit cloudflare/security-audit-skill/skills/security-audit\n' \
  CLOUDFLARE_SECURITY_AUDIT_REF=cloudflare/security-audit-skill/skills/security-audit
skills_step_check "a ref without the directory -> fails, naming the ref" 1 \
  "planning-with-files OthmanAdi/planning-with-files#26dd3ebf266a91e877470da4cc35f56fefa63cf1" \
  PLANNING_WITH_FILES_REF=OthmanAdi/planning-with-files#26dd3ebf266a91e877470da4cc35f56fefa63cf1

exit "$fail"
