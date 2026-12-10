#!/usr/bin/env bash
# Run inside WSL, from the terminal of a VS Code window connected to WSL.
# Installs the extensions that vscode-extensions.json marks "wsl" into VS Code's
# WSL server, skipping any already there. Safe to run again.
# Exit status 3 means no VS Code server was found in WSL yet.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
manifest="${VSCODE_EXTENSIONS_MANIFEST:-$here/vscode-extensions.json}"

# Node.js reads the manifest. setup-wsl-node.sh installs it through mise.
if command -v mise >/dev/null 2>&1; then
  node_cmd=(mise exec -- node)
elif command -v node >/dev/null 2>&1; then
  node_cmd=(node)
else
  echo "Node.js isn't installed. Run setup-wsl-node.sh first." >&2
  exit 1
fi

# The CLI that installs into WSL: in a VS Code WSL terminal, `code` is the
# server's remote CLI; otherwise use the newest server's own CLI if one exists.
# The Windows `code` on PATH would install on Windows, so it is never used.
cli=""
code_path="$(command -v code 2>/dev/null || true)"
if [[ -n "$code_path" && "$code_path" == */remote-cli/* ]]; then
  cli="$code_path"
else
  for candidate in "$HOME"/.vscode-server/bin/*/bin/code-server "$HOME"/.vscode-server/cli/servers/*/server/bin/code-server; do
    if [[ -x "$candidate" && ( -z "$cli" || "$candidate" -nt "$cli" ) ]]; then
      cli="$candidate"
    fi
  done
fi
if [[ -z "$cli" ]]; then
  echo "No Visual Studio Code server found in WSL. Open a folder in WSL from Visual Studio Code once, then run this from its terminal." >&2
  exit 3
fi

list="$("${node_cmd[@]}" -e '
  const { extensions } = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
  for (const e of extensions) if (e.where.includes("wsl")) console.log(e.id);
' "$manifest")" || {
  echo "Couldn't read $manifest with ${node_cmd[*]}." >&2
  exit 1
}
mapfile -t wanted <<<"$list"
if [[ -z "$list" ]]; then
  echo "$manifest lists no WSL extensions." >&2
  exit 1
fi

installed="$("$cli" --list-extensions | tr '[:upper:]' '[:lower:]')" || {
  echo "Couldn't list extensions with $cli. Run this from a new Visual Studio Code WSL terminal." >&2
  exit 1
}

failed=()
added=0
for id in "${wanted[@]}"; do
  if grep -qxF "${id,,}" <<<"$installed"; then
    continue
  fi
  if "$cli" --install-extension "$id"; then
    added=$((added + 1))
  else
    failed+=("$id")
  fi
done

if ((${#failed[@]})); then
  echo "These failed: ${failed[*]}" >&2
  exit 1
fi
echo "WSL extensions: $added added, $((${#wanted[@]} - added)) already there."
