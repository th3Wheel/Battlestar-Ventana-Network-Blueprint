import { spawnSync } from 'node:child_process';
import { chmodSync, copyFileSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { delimiter, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parse, type ParseError } from 'jsonc-parser';
import { describe, expect, it } from 'vitest';

// wsl/vscode-profile/vscode-extensions.json says where each VS Code extension installs.
// The Windows and WSL scripts read it directly; SSH hosts read settings.jsonc, so that
// list is checked against the manifest here.

const PROFILE = new URL('../wsl/vscode-profile/', import.meta.url);

type Place = 'windows' | 'wsl' | 'ssh';
interface Entry {
  id: string;
  where: Place[];
  why: string;
}

function readJsonc(name: string): unknown {
  const errors: ParseError[] = [];
  const value: unknown = parse(readFileSync(new URL(name, PROFILE), 'utf8'), errors, { allowTrailingComma: true });
  expect(errors, `${name} should parse`).toEqual([]);
  return value;
}

const manifest = JSON.parse(readFileSync(new URL('vscode-extensions.json', PROFILE), 'utf8')) as {
  extensions: Entry[];
};
const settings = readJsonc('settings.jsonc') as Record<string, unknown>;
const lower = (ids: string[]) => ids.map((id) => id.toLowerCase());

describe('VS Code extension placement', () => {
  it('lists each extension once, in a known place', () => {
    const ids = lower(manifest.extensions.map((e) => e.id));
    expect(new Set(ids).size).toBe(ids.length);
    for (const e of manifest.extensions) {
      expect(e.where.length, e.id).toBeGreaterThan(0);
      expect(
        e.where.every((w) => w === 'windows' || w === 'wsl' || w === 'ssh'),
        e.id
      ).toBe(true);
    }
  });

  it('puts exactly the "ssh" entries in remote.SSH.defaultExtensions', () => {
    const ssh = manifest.extensions.filter((e) => e.where.includes('ssh')).map((e) => e.id);
    expect(lower(settings['remote.SSH.defaultExtensions'] as string[]).sort()).toEqual(lower(ssh).sort());
  });

  it('no longer copies every extension to every remote', () => {
    expect(settings).not.toHaveProperty('remote.defaultExtensionsIfInstalledLocally');
  });
});

describe('Markdown settings', () => {
  it('leaves Markdown notes unformatted on save', () => {
    expect(settings['[markdown]']).toMatchObject({
      'editor.formatOnSave': false,
      'files.trimTrailingWhitespace': false,
    });
  });
});

describe('Theme settings', () => {
  it('uses Battlestar Ventana Night in the dark and light slots', () => {
    expect(settings).toMatchObject({
      'workbench.colorTheme': 'Battlestar Ventana Night',
      'workbench.preferredDarkColorTheme': 'Battlestar Ventana Night',
      'workbench.preferredLightColorTheme': 'Battlestar Ventana Night',
      'window.autoDetectColorScheme': false,
      'window.autoDetectHighContrast': false,
    });
  });
});

// The Windows script runs under PowerShell, which GitHub's Linux runners have.
// The stub `code` below is a shell script, so these tests don't run on Windows,
// where PowerShell would find the real code.cmd and install into VS Code.
const hasPwsh = process.platform !== 'win32' && spawnSync('pwsh', ['-NoProfile', '-Command', 'exit 0']).status === 0;

describe.skipIf(!hasPwsh)('install-windows-extensions.ps1', () => {
  // Runs a copy of the script next to the given manifest, with a stub `code`
  // that records each install instead of touching VS Code.
  function run(manifest: string | undefined, args: string[] = []) {
    const dir = mkdtempSync(join(tmpdir(), 'win-ext-'));
    try {
      copyFileSync(
        fileURLToPath(new URL('install-windows-extensions.ps1', PROFILE)),
        join(dir, 'install-windows-extensions.ps1')
      );
      if (manifest !== undefined) writeFileSync(join(dir, 'vscode-extensions.json'), manifest);
      const log = join(dir, 'installed.log');
      writeFileSync(join(dir, 'code'), `#!/bin/sh\necho "$2" >> '${log}'\n`);
      chmodSync(join(dir, 'code'), 0o755);
      const result = spawnSync(
        'pwsh',
        ['-NoProfile', '-NonInteractive', '-File', join(dir, 'install-windows-extensions.ps1'), ...args],
        { encoding: 'utf8', env: { ...process.env, PATH: `${dir}${delimiter}${process.env.PATH ?? ''}` } }
      );
      let installed: string[] = [];
      try {
        installed = readFileSync(log, 'utf8').split('\n').filter(Boolean);
      } catch {
        // Nothing was installed.
      }
      // pwsh wraps long error lines with a "|" gutter; join them back up.
      const output = `${result.stdout}${result.stderr}`.replace(/\s*\n\s*\|?\s*/g, ' ');
      return { status: result.status, output, installed };
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  }

  it('installs only the "windows" entries', () => {
    const real = readFileSync(new URL('vscode-extensions.json', PROFILE), 'utf8');
    const { status, installed } = run(real);
    expect(status).toBe(0);
    const windows = manifest.extensions.filter((e) => e.where.includes('windows')).map((e) => e.id);
    expect(installed).toEqual(windows);
  });

  it('also installs the theme .vsix when -ThemeVsix is given', () => {
    const real = readFileSync(new URL('vscode-extensions.json', PROFILE), 'utf8');
    const dir = mkdtempSync(join(tmpdir(), 'theme-'));
    try {
      const vsix = join(dir, 'battlestar-ventana-theme-0.1.0.vsix');
      writeFileSync(vsix, '');
      const { status, output, installed } = run(real, ['-ThemeVsix', vsix]);
      expect(status).toBe(0);
      const windows = manifest.extensions.filter((e) => e.where.includes('windows')).map((e) => e.id);
      expect(installed).toEqual([...windows, vsix]);
      expect(output).toContain('and the Battlestar Ventana theme installed');
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });

  it('passes code a plain path when -ThemeVsix is provider-qualified', () => {
    const real = readFileSync(new URL('vscode-extensions.json', PROFILE), 'utf8');
    const dir = mkdtempSync(join(tmpdir(), 'theme-'));
    try {
      const vsix = join(dir, 'battlestar-ventana-theme-0.1.0.vsix');
      writeFileSync(vsix, '');
      const { status, installed } = run(real, ['-ThemeVsix', `Microsoft.PowerShell.Core\\FileSystem::${vsix}`]);
      expect(status).toBe(0);
      expect(installed.at(-1)).toBe(vsix);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });

  it('installs nothing when the theme .vsix is missing', () => {
    const real = readFileSync(new URL('vscode-extensions.json', PROFILE), 'utf8');
    const missing = join(tmpdir(), 'no-such-dir', 'battlestar-ventana-theme.vsix');
    const { status, output, installed } = run(real, ['-ThemeVsix', missing]);
    expect(status).toBe(1);
    expect(output).toContain('Theme file not found');
    expect(installed).toEqual([]);
  });

  it('fails when the manifest is missing', () => {
    const { status, output, installed } = run(undefined);
    expect(status).toBe(1);
    expect(output).toContain("Couldn't read");
    expect(installed).toEqual([]);
  });

  it('fails when the manifest is not valid JSON', () => {
    const { status, output, installed } = run('{ "extensions": [');
    expect(status).toBe(1);
    expect(output).toContain("Couldn't read");
    expect(installed).toEqual([]);
  });

  it('fails when the manifest lists no Windows extensions', () => {
    const onlyWsl = JSON.stringify({ extensions: [{ id: 'charliermarsh.ruff', where: ['wsl'], why: 'test' }] });
    const { status, output, installed } = run(onlyWsl);
    expect(status).toBe(1);
    expect(output).toContain('lists no Windows extensions');
    expect(installed).toEqual([]);
  });
});

describe('setup-wsl-node.sh shell activation', () => {
  // Runs the script's add_activation function on its own, against a temp rc file.
  const script = readFileSync(new URL('setup-wsl-node.sh', PROFILE), 'utf8');
  const fn = /^add_activation\(\) \{\n[\s\S]*?^\}$/m.exec(script)?.[0];

  function activate(initial: string | undefined, times = 1): string {
    expect(fn, 'add_activation should be in setup-wsl-node.sh').toBeDefined();
    const dir = mkdtempSync(join(tmpdir(), 'rc-'));
    try {
      const rc = join(dir, '.bashrc');
      if (initial !== undefined) writeFileSync(rc, initial);
      for (let i = 0; i < times; i++) {
        const result = spawnSync('bash', ['-c', `${fn ?? ''}\nadd_activation "$1" bash`, 'bash', rc], {
          encoding: 'utf8',
        });
        expect(result.status, result.stderr).toBe(0);
      }
      return readFileSync(rc, 'utf8');
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  }

  const line = 'eval "$(mise activate bash)"\n';

  it('starts a new line when the file has no final line break', () => {
    expect(activate("alias ll='ls -l'")).toBe(`alias ll='ls -l'\n${line}`);
  });

  it('adds no blank line when the file ends with a line break', () => {
    expect(activate("alias ll='ls -l'\n")).toBe(`alias ll='ls -l'\n${line}`);
  });

  it('creates a missing file and handles an empty one', () => {
    expect(activate(undefined)).toBe(line);
    expect(activate('')).toBe(line);
  });

  it('adds the line only once', () => {
    expect(activate("alias ll='ls -l'", 2)).toBe(`alias ll='ls -l'\n${line}`);
  });
});
