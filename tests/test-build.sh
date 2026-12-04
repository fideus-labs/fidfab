#!/usr/bin/env bash
# test-build.sh — host-side check that docker/build.sh passes the host's claude / codex
# version to the build as a floor (">=<version>") unless the version is set by hand, and
# that the Dockerfile quotes the specs that receive it, that PONYTAIL_REF reaches the build
# when set, that a host git URL rewrite reaches the build only when it is safe to, and that
# the target is the one asked for or else the one the host's NVIDIA driver calls for, and
# that an nvidia build says whether Fabro's sandboxes get the GPUs. Stubs docker, claude,
# codex and nvidia-smi.
set -euo pipefail
cd "$(dirname "$0")/.."

tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"
# `docker build` logs its claude / codex version build args; `docker info` answers with
# Docker's default runtime.
cat > "$tmp/bin/docker" <<'STUB'
#!/usr/bin/env bash
if [[ "$1" == info ]]; then echo "${HOST_runtime:-runc}"; exit; fi
printf '%s\n' "$@" | grep -E '^(CLAUDE_CODE|CODEX)_VERSION=' | tr '\n' ' ' > "$FIDFAB_TEST_LOG"
printf '%s\n' "$@" > "$FIDFAB_TEST_LOG.all"
STUB
printf '#!/usr/bin/env bash\necho "${HOST_claude:?}"\n' > "$tmp/bin/claude"
printf '#!/usr/bin/env bash\necho "${HOST_codex:?}"\n'  > "$tmp/bin/codex"
# Without HOST_nvidia it fails as on a host without the driver, whatever this host has.
printf '#!/usr/bin/env bash\necho "${HOST_nvidia:?}"\n' > "$tmp/bin/nvidia-smi"
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH" FIDFAB_TEST_LOG="$tmp/calls"
unset CLAUDE_CODE_VERSION CODEX_VERSION PONYTAIL_REF HOST_nvidia HOST_runtime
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

# The ponytail plugin's ref is pinned in the Dockerfile; an override reaches the build.
ref_check() { # name, expected PONYTAIL_REF build arg or "" for none
  local got; got="$(grep -E '^PONYTAIL_REF=' "$FIDFAB_TEST_LOG.all" || true)"
  if [[ "$got" == "$2" ]]; then echo "ok   $1"; else echo "FAIL $1: ${got:-no PONYTAIL_REF}"; fail=1; fi
}
docker/build.sh >/dev/null
ref_check "no PONYTAIL_REF -> the Dockerfile's pin" ""
PONYTAIL_REF='DietrichGebert/ponytail#v5.3.3' docker/build.sh >/dev/null
ref_check "PONYTAIL_REF -> passed to the build" "PONYTAIL_REF=DietrichGebert/ponytail#v5.3.3"

# The target is --nvidia or --cpu, or else nvidia where nvidia-smi reports a driver. The
# nvidia target takes the driver version along, for a torch that driver supports.
target_check() { # name, expected target build args, build.sh arguments...
  local name="$1" want="$2" got; shift 2
  docker/build.sh "$@" >/dev/null
  got="$(grep -E '^(FIDFAB_TARGET|NVIDIA_DRIVER_VERSION)=' "$FIDFAB_TEST_LOG.all" | tr '\n' ' ')"
  if [[ "$got" == "$want" ]]; then echo "ok   $name"; else echo "FAIL $name: $got"; fail=1; fi
}
target_check "no NVIDIA driver -> cpu" "FIDFAB_TARGET=cpu "
target_check "no NVIDIA driver, --nvidia -> nvidia with PyPI's torch" "FIDFAB_TARGET=nvidia " --nvidia
HOST_nvidia="NVIDIA-SMI has failed because it couldn't communicate with the NVIDIA driver." \
  target_check "nvidia-smi fails on stdout -> cpu" "FIDFAB_TARGET=cpu "
export HOST_nvidia=$'550.163.01\n550.163.01'
target_check "NVIDIA driver, two GPUs -> nvidia for that driver" "FIDFAB_TARGET=nvidia NVIDIA_DRIVER_VERSION=550.163.01 "
target_check "NVIDIA driver, --cpu -> cpu" "FIDFAB_TARGET=cpu " --cpu
target_check "target after the repository arguments" "FIDFAB_TARGET=cpu " "" main fidfab:named --cpu
if grep -qx fidfab:named "$FIDFAB_TEST_LOG.all"; then echo "ok   a target option is not a positional argument"; else echo "FAIL the image tag was lost: $(tr '\n' ' ' < "$FIDFAB_TEST_LOG.all")"; fail=1; fi
: > "$FIDFAB_TEST_LOG.all"
if docker/build.sh --gpu >/dev/null 2>&1 || [[ -s "$FIDFAB_TEST_LOG.all" ]]; then echo "FAIL an unknown option reached docker build"; fail=1; else echo "ok   an unknown option is refused"; fi
unset HOST_nvidia

# A sandbox has the GPUs only where the NVIDIA runtime is Docker's default, so an nvidia
# build ends by saying whether it is, with the commands that make it so when it is not.
note_check() { # name, text the output has, text it does not have, build.sh arguments...
  local name="$1" has="$2" lacks="$3" out; shift 3
  out="$(docker/build.sh "$@")"
  if [[ "$out" == *"$has"* && "$out" != *"$lacks"* ]]; then echo "ok   $name"; else echo "FAIL $name: $out"; fail=1; fi
}
note_check "nvidia image, Docker's default runtime runc -> how to make nvidia the default" \
  "sudo nvidia-ctk runtime configure --runtime=docker --set-as-default" "get this host's GPUs" --nvidia
HOST_runtime=nvidia note_check "nvidia image, default runtime nvidia -> sandboxes get the GPUs" \
  "get this host's GPUs" "sudo" --nvidia
note_check "cpu image -> nothing about GPUs" "Built " "GPU" --cpu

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
# version: the Dockerfile has a stage for each target build.sh takes, builds the one named,
# and gives that version to uv. Checked here because CI builds no image.
for want in 'FROM base AS target-nvidia' 'FROM base AS target-cpu' 'FROM target-${FIDFAB_TARGET}'; do
  if grep -qxF "$want" docker/Dockerfile; then echo "ok   Dockerfile has $want"; else echo "FAIL Dockerfile lacks $want"; fail=1; fi
done
if grep -qF 'UV_CUDA_DRIVER_VERSION="${NVIDIA_DRIVER_VERSION}"' docker/Dockerfile; then
  echo "ok   Dockerfile gives uv the driver version"; else echo "FAIL Dockerfile does not give uv NVIDIA_DRIVER_VERSION"; fail=1
fi

exit "$fail"
