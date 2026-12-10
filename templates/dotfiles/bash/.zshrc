# ── Battlestar Ventana — Zsh dotfile ─────────────────────────────────────────
# Deployed by: bash scripts/deploy-dotfiles.sh
# Source:      templates/dotfiles/bash/.zshrc

# ── PATH: ensure ~/.local/bin is included (pip --user installs here) ──────────
if [[ ":$PATH:" != *":$HOME/.local/bin:"* ]]; then
    export PATH="$HOME/.local/bin:$PATH"
fi

# ── mise: per-project tool versions such as Node.js ───────────────────────────
# Installed by wsl/vscode-profile/setup-wsl-node.sh
if command -v mise &>/dev/null; then
    eval "$(mise activate zsh)"
fi

# ── thefuck ───────────────────────────────────────────────────────────────────
# https://github.com/nvbn/thefuck  |  install: pip3 install thefuck --user
if command -v thefuck &>/dev/null; then
    eval "$(thefuck --alias fuck)"
fi
# ─────────────────────────────────────────────────────────────────────────────
