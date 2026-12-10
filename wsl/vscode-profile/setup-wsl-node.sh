#!/usr/bin/env bash
# Run inside WSL (Debian 11+ or Ubuntu 22.04+), not in PowerShell.
# Installs mise from its apt repository, then Node.js 26 LTS through mise, and
# has mise follow each project's .node-version file, then installs the WSL
# VS Code extensions from vscode-extensions.json. Safe to run again.
set -euo pipefail

if ! command -v mise >/dev/null 2>&1; then
  sudo apt-get update
  sudo apt-get install -y extrepo
  sudo extrepo enable mise
  sudo apt-get update
  sudo apt-get install -y mise
fi

# Read .nvmrc and .node-version in projects (mise ignores them by default).
if ! mise settings get idiomatic_version_file_enable_tools 2>/dev/null | grep -qw node; then
  mise settings add idiomatic_version_file_enable_tools node
fi

# Default Node.js for anywhere without a version file.
mise use --global node@26

# Put mise's Node.js on PATH in new shells: always for Bash, and for Zsh when
# ~/.zshrc exists or Zsh is the login shell. The Battlestar Ventana .bashrc and
# .zshrc templates already do this; each line is only added if missing.
# shellcheck disable=SC2016 # the lines are written to the rc files as is, to expand there
add_activation() {
  local rc="$1" shell="$2"
  if ! grep -q "mise activate $shell" "$rc" 2>/dev/null; then
    # Start on a new line if the file doesn't end with one.
    if [ -s "$rc" ] && [ -n "$(tail -c 1 "$rc")" ]; then
      printf '\n' >>"$rc"
    fi
    printf 'eval "$(mise activate %s)"\n' "$shell" >>"$rc"
  fi
}
add_activation "$HOME/.bashrc" bash
if [ -f "$HOME/.zshrc" ] || [ "${SHELL##*/}" = zsh ]; then
  add_activation "$HOME/.zshrc" zsh
fi

mise exec -- node --version

# Install the extensions marked "wsl" in vscode-extensions.json. Before VS Code
# has connected to WSL once there is no server to install into, so say how to
# finish later instead of failing.
status=0
"$(dirname "${BASH_SOURCE[0]}")/install-wsl-extensions.sh" || status=$?
if [ "$status" -eq 3 ]; then
  echo "Skipped the VS Code extensions: run install-wsl-extensions.sh from a VS Code WSL terminal later."
elif [ "$status" -ne 0 ]; then
  exit "$status"
fi

echo "Done. Open a new terminal (or source your ~/.bashrc or ~/.zshrc) to use node and npm."
