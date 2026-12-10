#!/usr/bin/env bash
# =============================================================================
# WSL dev bootstrap (written for Ubuntu 26.04)
#
#   Tool                                     Installed via              Updated by
#   Node LTS                                 nvm                        nvm install --lts
#   pnpm                                     standalone installer       pnpm self-update
#   TypeScript                               pnpm global                pnpm update -g
#   Python tooling                           uv (no pip)                uv self update
#   Ansible, just                            uv tool                    uv tool upgrade --all
#   SDKMAN (you install Java yourself)       sdkman.io installer        sdk selfupdate
#
# The 'playbook' step runs setup-wsl-dev.yml (Ansible), which installs
# ripgrep, .NET SDK 10, age, SOPS, hcloud, AWS CLI v2 and Terraform. See that file.
#
# Usage:
#   bash setup-wsl-dev.sh                 # everything
#   bash setup-wsl-dev.sh sdkman node     # only selected steps
#
# Steps: base node pnpm typescript uv just ansible playbook sdkman
# (sdkman runs last: SDKMAN's docs say its .bashrc snippet must be at the end of the file)
# Re-runnable: steps skip or update what is already installed.
# =============================================================================

set -o pipefail   # deliberately no -e / -u: nvm and SDKMAN aren't safe under them

ANSIBLE_PYTHON="${ANSIBLE_PYTHON:-3.14}"    # newest Python ansible-core supports (3.12-3.14)
BIN_DIR="$HOME/.local/bin"
ALL_STEPS=(base node pnpm typescript uv just ansible playbook sdkman)
PLAYBOOK="$(dirname "$0")/setup-wsl-dev.yml"
FAILED=()

log()  { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m!!  %s\033[0m\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

path_prepend() { case ":$PATH:" in *":$1:"*) ;; *) PATH="$1:$PATH" ;; esac; }

# Latest release tag via redirect (avoids GitHub API rate limits).
latest_tag() {
  curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$1/releases/latest" | sed 's#.*/tag/##'
}

# Migration from older versions of this script, which put just in ~/.local/bin.
# That copy would shadow the new one, since ~/.local/bin comes first in PATH.
#   $1 binary name   $2 where the new install lives
drop_local_bin() {
  if [[ -f "$BIN_DIR/$1" ]]; then
    rm -f "$BIN_DIR/$1"
    warn "Removed old $BIN_DIR/$1 so $2 is used"
  fi
}

# Make everything installed so far visible to this script's shell.
load_env() {
  path_prepend "$BIN_DIR"
  # shellcheck disable=SC1091
  [[ -s "$HOME/.sdkman/bin/sdkman-init.sh" ]] && source "$HOME/.sdkman/bin/sdkman-init.sh"
  export NVM_DIR="$HOME/.nvm"
  # shellcheck disable=SC1091
  [[ -s "$NVM_DIR/nvm.sh" ]] && source "$NVM_DIR/nvm.sh"
  export PNPM_HOME="$HOME/.local/share/pnpm"
  path_prepend "$PNPM_HOME"
  path_prepend "$PNPM_HOME/bin"   # pnpm 11+ keeps its binaries and global packages here
  export PATH
}

# ----------------------------------------------------------------------------- steps

step_base() {
  sudo apt-get update || return 1
  sudo apt-get install -y \
    curl wget git ca-certificates gnupg zip unzip tar build-essential bash-completion || return 1
  mkdir -p "$BIN_DIR"
}

step_node() {
  export NVM_DIR="$HOME/.nvm"
  if [[ ! -s "$NVM_DIR/nvm.sh" ]]; then
    local ver; ver="$(latest_tag nvm-sh/nvm)"; ver="${ver:-v0.41.0}"
    curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/${ver}/install.sh" | bash || return 1
    load_env
  fi
  nvm install --lts || return 1
  nvm alias default 'lts/*'
}

step_pnpm() {
  # Standalone pnpm: independent of whichever Node version nvm has active.
  if ! have pnpm; then
    curl -fsSL https://get.pnpm.io/install.sh | sh - || return 1
    load_env
  else
    pnpm self-update || true
  fi
  have pnpm
}

step_typescript() {
  have pnpm || { warn "pnpm missing, run the pnpm step first"; return 1; }
  have node || { warn "node missing, run the node step first"; return 1; }
  pnpm add -g typescript
}

step_uv() {
  if ! have uv; then
    curl -LsSf https://astral.sh/uv/install.sh | sh || return 1
    load_env
  else
    uv self update || true
  fi
  uv python install   # uv-managed Python, separate from Ubuntu's /usr/bin/python3
}

step_just() {
  have uv || { warn "uv missing, run the uv step first"; return 1; }
  # A plain file here is a copy from the oldest versions of this script (uv's is a symlink);
  # uv refuses to overwrite it.
  [[ -L "$BIN_DIR/just" ]] || drop_local_bin just "uv's just"
  # just's README documents this: the PyPI package 'rust-just' ships the just binary.
  uv tool install --upgrade rust-just || return 1

  # Migration from older versions of this script (apt package, /usr/bin/just).
  if dpkg-query -W -f='${Status}' just 2>/dev/null | grep -q 'ok installed'; then
    sudo apt-get remove -y just || return 1
    warn "Removed the apt 'just' package so $BIN_DIR/just is used"
  fi

  # The apt package shipped bash completion; this one doesn't. just's README recommends
  # this file, which the bash-completion package lazy-loads, so no .bashrc lines needed.
  hash -r
  local comp_dir="$HOME/.local/share/bash-completion/completions"
  mkdir -p "$comp_dir" && just --completions bash > "$comp_dir/just"
  [[ "$(command -v just)" == "$BIN_DIR/just" ]] || warn "just resolves to $(command -v just), expected $BIN_DIR/just"
  have just
}

step_ansible() {
  have uv || { warn "uv missing, run the uv step first"; return 1; }
  # Full 'ansible' package (includes hetzner.hcloud collection) with ansible-core's CLIs.
  # requests + python-dateutil are needed by the hetzner.hcloud modules/inventory plugin.
  # --python: ansible-core declares no upper Python bound, so without it uv uses the newest
  # Python (3.15), which ansible-core doesn't support yet and crashes on.
  # --managed-python: without it uv picks Ubuntu's /usr/bin/python3.14 when it has no 3.14 of its own.
  uv tool install --upgrade \
    --managed-python --python "$ANSIBLE_PYTHON" \
    --with-executables-from ansible-core \
    --with requests --with python-dateutil \
    ansible
}

step_playbook() {
  have ansible-playbook || { warn "ansible missing, run the ansible step first"; return 1; }
  # -K: Ansible asks for your sudo password itself ("BECOME password").
  ansible-playbook -i localhost, -K "$PLAYBOOK"
}

step_sdkman() {
  # SDKMAN's documented install (sdkman.io/install). Java itself is up to you:
  #   sdk list java   then   sdk install java <identifier>
  if [[ -d "$HOME/.sdkman" ]]; then
    echo "SDKMAN already installed, skipping (it updates itself; or run: sdk selfupdate)"
  else
    curl -s "https://get.sdkman.io" | bash || return 1
  fi
  # shellcheck disable=SC1091
  source "$HOME/.sdkman/bin/sdkman-init.sh" || return 1
  sdk version
}

# ----------------------------------------------------------------------------- main

if [[ $EUID -eq 0 ]]; then
  echo "Run this as your normal WSL user (it uses sudo where needed), not as root." >&2
  exit 1
fi
# shellcheck disable=SC1091
. /etc/os-release
if [[ "$ID" != "ubuntu" && "$ID" != "debian" && "$ID_LIKE" != *debian* ]]; then
  echo "This script expects Ubuntu/Debian (found: $ID)." >&2
  exit 1
fi
if [[ "$ID" == "ubuntu" && "$VERSION_ID" != "26.04" ]]; then
  warn "Written for Ubuntu 26.04 (you have $VERSION_ID): apt may lack the .NET SDK package here"
fi
[[ "$PWD" == /mnt/* ]] && warn "You're under /mnt (Windows drive). Keep your projects in ~ for speed and sane permissions."

steps=("$@")
[[ ${#steps[@]} -eq 0 ]] && steps=("${ALL_STEPS[@]}")

sudo -v || exit 1
load_env

for s in "${steps[@]}"; do
  if ! declare -F "step_$s" >/dev/null; then warn "Unknown step: $s (ripgrep, dotnet, age, sops, hcloud, aws and terraform are in the playbook step)"; continue; fi
  log "$s"
  if ! "step_$s"; then FAILED+=("$s"); warn "Step '$s' failed, continuing"; fi
  load_env
done

log "Versions"
check() {
  local name="$1"; shift
  local path; path="$(command -v "$name" 2>/dev/null)"
  if [[ -z "$path" ]]; then printf '  %-10s %s\n' "$name" "(not found)"; return; fi
  [[ "$path" == /mnt/* ]] && warn "$name resolves to a Windows binary: $path"
  local out; out="$("$@" 2>&1)"   # read everything; '| head -1' makes some CLIs crash on a broken pipe
  printf '  %-10s %s\n' "$name" "${out%%$'\n'*}"
}
check rg        rg --version
check just      just --version
check node      node -v
check pnpm      pnpm -v
check tsc       tsc -v
check uv        uv -V
check dotnet    dotnet --version
check hcloud    hcloud version
check aws       aws --version
check age       age --version
check sops      sops --version
check terraform terraform -version
check ansible   ansible --version
sdk_ver() { sdk version 2>/dev/null | grep -m1 -E '[0-9]+\.[0-9]+'; }
check sdk       sdk_ver

if [[ ${#FAILED[@]} -gt 0 ]]; then
  warn "Failed steps: ${FAILED[*]}  (re-run with: bash $0 ${FAILED[*]})"
fi
echo
echo "Done. Open a new terminal (or run: exec bash) so all PATH changes apply."
