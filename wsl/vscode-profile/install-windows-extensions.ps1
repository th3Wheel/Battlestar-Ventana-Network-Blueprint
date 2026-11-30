# Run in PowerShell on Windows (not in WSL). Installs the shared extension set
# into VS Code on the Windows side. On the next WSL connection, the
# remote.defaultExtensionsIfInstalledLocally setting copies the workspace
# extensions into WSL.

if (-not (Get-Command code -ErrorAction SilentlyContinue)) {
    Write-Error "The 'code' command isn't on PATH. Reinstall VS Code with 'Add to PATH' ticked, then open a new PowerShell window."
    exit 1
}

$extensions = @(
    # Runs on Windows (UI side)
    "ms-vscode-remote.remote-wsl",
    # Copied into WSL on connect
    "dbaeumer.vscode-eslint",
    "esbenp.prettier-vscode",
    "TypeScriptTeam.native-preview",
    "redhat.vscode-yaml",
    "ms-python.python",
    "ms-python.debugpy",
    "ms-python.vscode-python-envs",
    "charliermarsh.ruff",
    "astral-sh.ty"
)

$failed = @()
foreach ($id in $extensions) {
    code --install-extension $id
    if ($LASTEXITCODE -ne 0) { $failed += $id }
}

if ($failed.Count -eq 0) {
    Write-Output "All $($extensions.Count) extensions installed."
} else {
    Write-Warning "These failed: $($failed -join ', ')"
    exit 1
}
