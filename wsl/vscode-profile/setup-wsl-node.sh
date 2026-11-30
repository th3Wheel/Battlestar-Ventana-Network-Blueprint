#!/usr/bin/env bash
# Run inside WSL (Debian 11+ or Ubuntu 22.04+), not in PowerShell.
# Installs mise from its apt repository, then Node.js 26 LTS through mise, and
# has mise follow each project's .node-version file. Safe to run again.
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

# Put mise's Node.js on PATH in new Bash shells. The Battlestar Ventana
# .bashrc template already does this; the line is only added if missing.
# shellcheck disable=SC2016 # the line is written to .bashrc as is, to expand there
activation='eval "$(mise activate bash)"'
if ! grep -q 'mise activate bash' "$HOME/.bashrc" 2>/dev/null; then
  printf '%s\n' "$activation" >>"$HOME/.bashrc"
fi

mise exec -- node --version
echo "Done. Open a new terminal (or run: source ~/.bashrc) to use node and npm."
