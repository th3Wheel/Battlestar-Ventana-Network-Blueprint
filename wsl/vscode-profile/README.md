# One Visual Studio Code profile for Windows and WSL

This folder implements the Visual Studio Code side of [WSL + Visual Studio Code Setup](../wsl-vscode-setup.md): one set of User settings and one extension list, used by Visual Studio Code on Windows and inside WSL. ESLint and Prettier work together, TypeScript 7 does the type checking, and Prettier formats YAML, Home Assistant files included. The toolchain it follows is in [Tech Stack Baseline](../../docs/tech-stack-baseline.md).

| File                             | Where it goes                                                                                |
| -------------------------------- | -------------------------------------------------------------------------------------------- |
| `settings.jsonc`                 | Windows: **Preferences: Open User Settings (JSON)**. WSL windows reuse it.                   |
| `remote-wsl-settings.jsonc`      | WSL window: **Preferences: Open Remote Settings (JSON) (WSL: _distro_)**                     |
| `vscode-extensions.json`         | Stays here: says whether each extension goes on Windows, in WSL or on SSH hosts              |
| `install-windows-extensions.ps1` | Run once in PowerShell on Windows                                                            |
| `setup-wsl-node.sh`              | Run once inside WSL: Node.js through mise, installed from apt, then the WSL extensions       |
| `install-wsl-extensions.sh`      | Run inside WSL after editing `vscode-extensions.json`                                        |
| `extensions.jsonc`               | Repos that mix Python and TypeScript, as `.vscode/extensions.json`                           |
| `starter-ts/`                    | A TypeScript project template: TypeScript 7, typed ESLint and Prettier, in this repo's style |

## How the pieces fit

Visual Studio Code runs as two halves when you open a WSL folder. The window, themes and keybindings run on Windows. Language tools (TypeScript 7, ESLint, Prettier, YAML, Python, ruff, ty) run inside WSL, next to the code.

```mermaid
flowchart LR
    subgraph WIN["Windows (UI side)"]
        US["User settings.json<br/>(shared)"]
        UIX["Windows extensions<br/>WSL, ESLint, Prettier,<br/>TypeScript 7, YAML"]
    end
    subgraph WSL["WSL (workspace side)"]
        RS["Remote settings.json<br/>(machine-scoped only)"]
        WX["Workspace extensions<br/>TypeScript 7, ESLint, Prettier,<br/>YAML, Python, ruff, ty"]
        P["Project: node_modules, .venv,<br/>eslint.config.ts, .prettierrc.json"]
    end
    subgraph SSH["SSH hosts"]
        SX["Prettier, YAML"]
    end
    M["vscode-extensions.json<br/>where each extension goes"]
    US -- "applies in WSL too;<br/>Remote overrides it" --> RS
    M -- "install-windows-extensions.ps1" --> UIX
    M -- "install-wsl-extensions.sh" --> WX
    M -- "remote.SSH.defaultExtensions<br/>installs on connect" --> SX
    WX -- "uses the project's own<br/>tsc / eslint / prettier / ruff / ty" --> P
```

| Thing                                                                                                | Carries into WSL?                              | What to do                                                 |
| ---------------------------------------------------------------------------------------------------- | ---------------------------------------------- | ---------------------------------------------------------- |
| User settings (most)                                                                                 | Yes, automatically                             | Keep them in Windows User settings                         |
| Settings with `machine` or `machine-overridable` scope (for example `python.defaultInterpreterPath`) | No                                             | Put them in Remote [WSL] settings                          |
| Themes, keybindings, the WSL extension                                                               | Yes, they run on Windows                       | Nothing                                                    |
| Workspace extensions                                                                                 | No, WSL keeps its own copies                   | `install-wsl-extensions.sh` installs the ones marked `wsl` |
| Settings Sync and Profiles                                                                           | Sync never moves extensions into or out of WSL | Optional, only for other PCs                               |

Precedence, lowest to highest: User, Remote, Workspace (`.vscode/settings.json`). Language-specific blocks such as `[yaml]` sit above all the plain settings, so a `[yaml]` formatter in User settings beats a plain `editor.defaultFormatter` in a project. A project's own `[yaml]` block still wins over yours.

## 1. Windows side

### 1.1 Use the Default profile

Stay on the **Default** profile (gear icon > Profiles shows which is active). Everything below lands in it, and new windows use it, unless a folder was already linked to another profile, in which case that folder reopens with its own. A named profile works too, but then the settings file and extensions belong to that profile, and you'd set it with **Use for New Windows** in the Profiles editor.

### 1.2 Choose where each extension goes

`vscode-extensions.json` lists every extension with `where` set to any of `windows`, `wsl` and `ssh`, and a one-line `why`. Its schema, `vscode-extensions.schema.json`, makes Visual Studio Code flag a misspelt place. As shipped:

| Extension                                              | Windows | WSL | SSH hosts |
| ------------------------------------------------------ | :-----: | :-: | :-------: |
| WSL (`ms-vscode-remote.remote-wsl`)                    |   yes   |     |           |
| ESLint                                                 |   yes   | yes |           |
| Prettier                                               |   yes   | yes |    yes    |
| TypeScript 7                                           |   yes   | yes |           |
| YAML                                                   |   yes   | yes |    yes    |
| Python, Python Debugger, Python Environments, Ruff, ty |         | yes |           |

Prettier and YAML go on SSH hosts so Home Assistant YAML still formats when you edit on the Home Assistant host. Python projects live in WSL, so the Python extensions stay there.

To move an extension, edit its `where`. Then rerun the install script for each place that changed. For `ssh`, update `remote.SSH.defaultExtensions` in `settings.jsonc` and in your User settings. `npm test` fails if `settings.jsonc` and the list disagree.

### 1.3 Install the extensions

In PowerShell on Windows, from a clone of this repository (a clone inside WSL is reachable as `\\wsl.localhost\<distro>\home\<you>\...`):

```powershell
powershell -ExecutionPolicy Bypass -File .\wsl\vscode-profile\install-windows-extensions.ps1
```

It checks that `code` is on PATH, installs the extensions marked `windows` (the WSL extension, ESLint, Prettier, TypeScript 7 and YAML), and ends with a one-line result. If `code` isn't found, reinstall Visual Studio Code with **Add to PATH** ticked, then open a new PowerShell window.

To install the Battlestar Ventana Night theme in the same run, add `-ThemeVsix` with the path to its `.vsix`:

```powershell
powershell -ExecutionPolicy Bypass -File .\wsl\vscode-profile\install-windows-extensions.ps1 -ThemeVsix "<path to battlestar-ventana-theme-0.1.0.vsix>"
```

The `.vsix` comes from the Battlestar Ventana design system repository: run `npm ci` and then `npm run package` in its `surfaces/vscode` folder.
Themes run on the Windows side, so WSL and SSH windows use it without installing anything there.
If the path is wrong, the script stops before installing anything.
To remove the theme, run `code --uninstall-extension th3wheel.battlestar-ventana-theme` then set `workbench.colorTheme` back to `Dark Modern` and delete the two `workbench.preferred...ColorTheme` lines.

### 1.4 Merge the shared User settings

1. In Visual Studio Code on Windows, run **Preferences: Open User Settings (JSON)**.
2. Copy the entries from `settings.jsonc` into it. Keep your own lines (font, zoom), and where both set the same key, take this file's value.
3. `settings.jsonc` sets the theme to **Battlestar Ventana Night** (installed in 1.3) for the normal, dark and light slots, so **Preferences: Toggle between Light/Dark Themes** keeps the dark theme. Picking a light theme by hand still changes it.
   Until the theme is installed, Visual Studio Code shows its default dark theme.
   If you'd rather use another dark theme, keep your own `workbench.colorTheme` line instead.
   Either way, `window.autoDetectColorScheme` and `window.autoDetectHighContrast` set to `false` stop Visual Studio Code switching to a light or light high-contrast theme when Windows does.
4. If an earlier version of this profile left `remote.defaultExtensionsIfInstalledLocally` in your User settings, delete it: it copies extensions to every remote, SSH hosts included. If you already have a `remote.SSH.defaultExtensions` list, add its entries to `vscode-extensions.json` with `ssh` rather than losing them.

What the settings do:

- **ESLint then Prettier on save.** `editor.codeActionsOnSave` runs ESLint's fixes, then `editor.formatOnSave` runs the formatter. eslint-config-prettier (in each project's ESLint config) turns off the ESLint rules that would fight Prettier.
- **Prettier formats YAML, Home Assistant included.** It's the formatter for JavaScript, TypeScript, JSON, CSS, SCSS, HTML and YAML, plus the `home-assistant` language mode that the Home Assistant Config Helper extension gives HA files.
  Prettier keeps tags such as `!secret` and `!include` and leaves Jinja templates inside strings alone.
  This repo's CI already checks YAML with Prettier, so saving in the editor gives the same result.
  TOML and shell scripts are left alone, and format-on-save is off for Markdown, so notes are saved as you wrote them.
- **Home Assistant and ESPHome tags.** `yaml.customTags` tells the Red Hat YAML extension about `!secret`, `!env_var`, `!input`, the `!include` family and ESPHome's `!lambda`, `!extend` and `!remove`, so it stops marking them as unknown tags.
- **TypeScript 7 in the editor.** `js/ts.experimental.useTsgo` switches JavaScript and TypeScript to the native TypeScript 7 language server from the TypeScript 7 extension (`TypeScriptTeam.native-preview`). To go back to the built-in one, run **Disable TypeScript 7 Language Server**.
- **Python keeps ruff and ty.** The `[python]` block uses Ruff as formatter and fixer, and ty is the language server with Pylance off.
- **LF line endings everywhere** (`files.eol`), so files made on Windows match Linux and Prettier. Markdown keeps trailing spaces, because two of them make a hard line break.
- **`remote.SSH.defaultExtensions`** is the `ssh` part of `vscode-extensions.json`: Prettier and YAML. Visual Studio Code installs them on every SSH host you open, such as the Home Assistant host, so saving a YAML file there formats it with Prettier too. Nothing else lands on SSH hosts.

## 2. WSL side

### 2.1 Install Node.js (inside WSL)

```bash
bash ~/Battlestar-Ventana-Network-Blueprint/wsl/vscode-profile/setup-wsl-node.sh
```

Use the path of your own clone.
The script installs [mise](https://mise.jdx.dev/) from its apt repository (through `extrepo`, as mise documents for Debian 11+ and Ubuntu 22.04+), installs Node.js 26 LTS as the default, and turns on mise's reading of `.node-version` and `.nvmrc` files, so each project gets its own Node version when you `cd` into it.
It adds `eval "$(mise activate bash)"` to `~/.bashrc` if it isn't there, and the Zsh line to `~/.zshrc` when that file exists or Zsh is your login shell.
Last, it runs `install-wsl-extensions.sh`. Before Visual Studio Code has connected to WSL there's nothing to install into, so the script says so and the step in 2.2 finishes the job.
The repository's dotfile templates for Bash and Zsh activate mise too, so redeploying dotfiles keeps it.
It's safe to run again.

### 2.2 Connect once and install the WSL extensions

1. In WSL, make a folder for your projects: `mkdir -p ~/code`.
2. Open it from Windows. In PowerShell, run `code --remote wsl+<distro> /home/<you>/code`, with your distro name from `wsl -l -v` (the default has a `*`) and your WSL username. Or in Visual Studio Code, run **WSL: Connect to WSL** (**WSL: Connect to WSL using Distro** if it isn't your default distro), then **File > Open Folder** and pick `~/code`. The bottom-left corner should show **WSL: _distro_**.

   Don't run `code .` in a plain WSL terminal for this: the canonical `wsl.conf` sets `appendWindowsPath=false`, so the Windows `code` command isn't on the path there. Inside a Visual Studio Code WSL window's terminal, `code` works.

3. In that window's terminal (**Terminal > New Terminal**), install the extensions marked `wsl`. It skips any already there, so it's safe to run again:

   ```bash
   bash ~/Battlestar-Ventana-Network-Blueprint/wsl/vscode-profile/install-wsl-extensions.sh
   ```

4. Open the Extensions view. Under **WSL: _distro_ - Installed** you should see TypeScript 7, ESLint, Prettier, YAML, Python, Python Debugger, Python Environments, Ruff and ty.

### 2.3 Add the WSL-only setting

In the WSL window, run **Preferences: Open Remote Settings (JSON) (WSL: _distro_)** and paste `remote-wsl-settings.jsonc`. It holds only `python.defaultInterpreterPath`, because that setting is machine-scoped: Visual Studio Code doesn't carry it from User settings into WSL.

## 3. Per project

### 3.1 TypeScript project

In a terminal of a Visual Studio Code WSL window (**Terminal > New Terminal**), where `code` works:

```bash
cp -r ~/Battlestar-Ventana-Network-Blueprint/wsl/vscode-profile/starter-ts ~/code/my-app
cd ~/code/my-app
sed -i 's/"name": "starter-ts"/"name": "my-app"/' package.json
git init
npm install
npm run check      # tsc (TypeScript 7), then eslint, then prettier --check
code .
```

Copy from the clone inside WSL, not from a Windows folder: copies from `/mnt/c` make every file executable and can bring `*:Zone.Identifier` files along. Trust the folder when Visual Studio Code asks. In Restricted Mode, ESLint and the Python extensions don't run at all, and Prettier falls back to its bundled copy instead of the project's.

#### How the starter uses TypeScript 7

TypeScript 7.0 is the native compiler, about ten times faster, but it ships without a programmatic API until 7.1. typescript-eslint's typed rules need that API, so typescript-eslint 8.74 still supports only TypeScript below 6.1. The starter follows the TypeScript team's side-by-side layout:

| Package name in `package.json` | What it installs                   | Used by                                                        |
| ------------------------------ | ---------------------------------- | -------------------------------------------------------------- |
| `@typescript/native`           | `typescript@^7.0.2` (TypeScript 7) | `tsc` in `npm run typecheck`, and the editor's language server |
| `typescript`                   | `@typescript/typescript6@^6.0.2`   | typescript-eslint only (its command is `tsc6`, never used)     |

So type checking on the command line and in the editor is TypeScript 7, and only typed linting runs on TypeScript 6. The starter's `.vscode/settings.json` points the TypeScript 7 extension at the project's own TypeScript 7 with `js/ts.tsdk.path`. When typescript-eslint supports TypeScript 7, drop the `typescript` alias, rename `@typescript/native` to `typescript`, and remove `js/ts.tsdk.path`.

What the starter holds:

| File                      | Role                                                                                                                                                                                                              |
| ------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `package.json`            | Dev dependencies and `lint`, `lint:fix`, `format`, `typecheck`, `check` scripts                                                                                                                                   |
| `eslint.config.ts`        | Flat config, typed: `@eslint/js` recommended for all JS and TS files, typescript-eslint `strictTypeChecked` and `stylisticTypeChecked` for TS, Node globals for plain JS, then `eslint-config-prettier/flat` last |
| `.prettierrc.json`        | Prettier settings, the same as this repo's: single quotes, ES5 trailing commas, 120 columns, LF                                                                                                                   |
| `tsconfig.json`           | Strict TypeScript, also covering `eslint.config.ts` so typed linting reaches it                                                                                                                                   |
| `.node-version`           | `26`, read by mise                                                                                                                                                                                                |
| `.gitattributes`          | Keeps LF in Git even when cloned on Windows                                                                                                                                                                       |
| `.vscode/extensions.json` | Recommends ESLint, Prettier and TypeScript 7                                                                                                                                                                      |
| `.vscode/settings.json`   | Points the editor at the project's TypeScript 7                                                                                                                                                                   |

Versions checked on npm on 30 Nov 2026: TypeScript 7.0.2, @typescript/typescript6 6.0.2, ESLint 10.16.0, typescript-eslint 8.74.0, eslint-config-prettier 10.1.9, prettier 3.10.1, jiti 2.7.0, globals 17.14.0.
Prettier is pinned exactly, as Prettier recommends, so a minor release can't reformat files on its own.
`jiti` is what lets ESLint read a `.ts` config file on Node.
No `eslint-plugin-prettier`: Prettier runs as the formatter, not as a linter rule.

The starter passes `npm run check`, and `tsc --version` reports 7.0.2. A test file with a type error, an unawaited promise and an `async` function without `await` was caught: the type error by TypeScript 7, the other two by typed ESLint.

### 3.2 Python project

Python projects use uv, ruff and ty as before. For a repository that mixes Python and TypeScript, use `extensions.jsonc` from this folder as `.vscode/extensions.json`, and add the starter's ESLint and Prettier files. Ruff formats `.py` files, Prettier the rest.

### 3.3 This repository

This repo's own `.vscode/settings.json` already uses Prettier as its default formatter. It also sets the Home Assistant tags and points the TypeScript 7 extension at the repo's TypeScript 7 (`package.json` has `typescript` 7.0.2).

## 4. Check it works

1. In a WSL window, open `src/index.ts` in your copy of the starter, add `export const x: any = 1;` and save. ESLint underlines `any`.
2. Break the indentation of a line and save. Prettier puts it back.
3. Open a Home Assistant YAML file from your own configuration, such as `configuration.yaml`. Break its indentation and save. Prettier fixes it, and `!secret` or `!include` lines show no unknown-tag warning.
4. In a `.ts` file, open the `{ }` language status next to **TypeScript** in the status bar. It names the TypeScript version in use, which should be 7.
5. In a uv project, put `import sys` above `import os` in a `.py` file and save. Ruff sorts them.
6. Open a Windows folder in a normal (non-WSL) window. The same dark theme and format on save apply.

## 5. Troubleshooting

- **ESLint does nothing.** It needs ESLint in the project (`npm install`) and a trusted folder. Check **Output > ESLint**. With ESLint 10 the extension only reads flat config (`eslint.config.*`).
- **npm install fails with ERESOLVE on typescript-eslint.** The `typescript` name points at TypeScript 7 instead of the `@typescript/typescript6` alias. Restore the two lines from the table in 3.1.
- **"This workspace is not trusted. Using the bundled version of prettier."** Trust the folder, then run **Developer: Reload Window**.
- **"Failed to load module… ensure you have run `npm install`".** Prettier is in `package.json` but not installed yet. Run `npm install`.
- **A Home Assistant file isn't formatted on save.** Check the language mode in the status bar. `YAML` and `Home Assistant` both use Prettier; anything else (for example `Ansible`) doesn't. Files listed in `.prettierignore`, such as this repo's Jinja templates in `ha/templates/`, are skipped on purpose.
- **Format on save uses the wrong formatter.** A project's `.vscode/settings.json` or another formatter extension overrides it. Run **Format Document With... > Configure Default Formatter**.
- **An extension didn't appear in WSL.** Check that it has `wsl` in `vscode-extensions.json`, then run `install-wsl-extensions.sh` from a terminal in a Visual Studio Code WSL window. "No Visual Studio Code server found in WSL" means Visual Studio Code hasn't connected to this distro yet.
- **Python or TypeScript extensions turned up on an SSH host.** An older copy of this profile, or another setting, still has `remote.defaultExtensionsIfInstalledLocally`. Delete it from User settings, then uninstall the extras on that host from the Extensions view.
- **`code: command not found` in WSL.** The canonical `wsl.conf` sets `appendWindowsPath=false`, so the Windows `code` command isn't on the path in a plain WSL terminal. Open the folder from Windows as in 2.2, or use the terminal inside a Visual Studio Code WSL window.
- **`node` not found after `setup-wsl-node.sh`.** Open a new terminal, or run `source ~/.bashrc`, so mise's activation line runs.
- **Typed lint is slow on big projects.** Typed rules need the TypeScript 6 program. If it drags, switch `strictTypeChecked` and `stylisticTypeChecked` to `strict` and `stylistic` and drop the `parserOptions` block. Type checking itself stays on TypeScript 7.
- **Files show as fully changed in Git after editing on Windows.** CRLF crept in. `files.eol` covers new files and `.gitattributes` covers Git; run `npm run format` to convert old ones.

## 6. Optional: Settings Sync

Turn it on only if you want the same setup on other PCs: Accounts menu > **Backup and Sync Settings**, choose **Settings**, **Extensions** and **Profiles**. It isn't needed for WSL, which reuses your Windows User settings directly. Sync skips machine-scoped settings, and it never moves extensions into or out of WSL, which is why `install-wsl-extensions.sh` does that job.

## Sources

- Visual Studio Code: [Developing in WSL](https://code.visualstudio.com/docs/remote/wsl), [settings precedence](https://code.visualstudio.com/docs/configure/settings), [configuration scopes](https://code.visualstudio.com/api/references/contribution-points), [Settings Sync](https://code.visualstudio.com/docs/configure/settings-sync) and [Profiles](https://code.visualstudio.com/docs/configure/profiles)
- Visual Studio Code: [Remote SSH "Always installed" extensions](https://code.visualstudio.com/docs/remote/ssh) for `remote.SSH.defaultExtensions`. `remote.defaultExtensionsIfInstalledLocally`, which an earlier version used, applies to every remote connection (`src/vs/workbench/contrib/remote/common/remote.contribution.ts` in [`microsoft/vscode`](https://github.com/microsoft/vscode))
- [Announcing TypeScript 7.0](https://devblogs.microsoft.com/typescript/announcing-typescript-7-0/): no API in 7.0, the `@typescript/typescript6` side-by-side setup, the Visual Studio Code extension
- [TypeScript 7 extension](https://marketplace.visualstudio.com/items?itemName=TypeScriptTeam.native-preview): `js/ts.experimental.useTsgo` and `js/ts.tsdk.path`
- typescript-eslint: [TypeScript 7.0.2 support issue](https://github.com/typescript-eslint/typescript-eslint/issues/12518) and [typed linting](https://typescript-eslint.io/getting-started/typed-linting)
- [YAML extension by Red Hat](https://github.com/redhat-developer/vscode-yaml): `yaml.customTags`
- Home Assistant: [YAML syntax](https://www.home-assistant.io/docs/configuration/yaml/), [splitting the configuration](https://www.home-assistant.io/docs/configuration/splitting_configuration/) and [blueprint inputs](https://www.home-assistant.io/docs/blueprint/schema/)
- ESPHome: [configuration types](https://esphome.io/guides/configuration-types/)
- [Prettier extension](https://github.com/prettier/prettier-vscode), [ESLint extension](https://github.com/microsoft/vscode-eslint), [eslint-config-prettier](https://github.com/prettier/eslint-config-prettier), [ESLint TypeScript config files](https://eslint.org/docs/latest/use/configure/configuration-files)
- mise: [installing from apt](https://mise.jdx.dev/installing-mise.html), [shell activation](https://mise.jdx.dev/shell-setup.html), [Node.js and `.node-version`](https://mise.jdx.dev/lang/node.html)
- [Node.js release schedule](https://github.com/nodejs/Release)
