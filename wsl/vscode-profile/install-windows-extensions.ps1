# Run in PowerShell on Windows (not in WSL). Installs the extensions that
# vscode-extensions.json marks "windows" into VS Code on the Windows side.
# WSL gets its own from install-wsl-extensions.sh, and SSH hosts from the
# remote.SSH.defaultExtensions setting.
#
# -ThemeVsix <path> also installs the Battlestar Ventana theme from its .vsix.

param(
    [string]$ThemeVsix
)

if ($ThemeVsix -and -not (Test-Path -LiteralPath $ThemeVsix -PathType Leaf)) {
    Write-Error "Theme file not found: $ThemeVsix"
    exit 1
}

if (-not (Get-Command code -ErrorAction SilentlyContinue)) {
    Write-Error "The 'code' command isn't on PATH. Reinstall VS Code with 'Add to PATH' ticked, then open a new PowerShell window."
    exit 1
}

$manifest = Join-Path $PSScriptRoot 'vscode-extensions.json'
try {
    $entries = (Get-Content -Raw -Encoding UTF8 -ErrorAction Stop $manifest | ConvertFrom-Json -ErrorAction Stop).extensions
} catch {
    Write-Error "Couldn't read ${manifest}: $($_.Exception.Message)"
    exit 1
}
$extensions = @(
    $entries |
        Where-Object { $_.where -contains 'windows' } |
        ForEach-Object { $_.id }
)
if ($extensions.Count -eq 0) {
    Write-Error "$manifest lists no Windows extensions."
    exit 1
}

$failed = @()
foreach ($id in $extensions) {
    code --install-extension $id
    if ($LASTEXITCODE -ne 0) { $failed += $id }
}

if ($ThemeVsix) {
    code --install-extension (Resolve-Path -LiteralPath $ThemeVsix).ProviderPath
    if ($LASTEXITCODE -ne 0) { $failed += $ThemeVsix }
}

if ($failed.Count -eq 0) {
    $theme = if ($ThemeVsix) { ' and the Battlestar Ventana theme' } else { '' }
    Write-Output "All $($extensions.Count) Windows extensions$theme installed."
} else {
    Write-Warning "These failed: $($failed -join ', ')"
    exit 1
}
