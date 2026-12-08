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

// The Windows script runs under PowerShell, which GitHub's Linux runners have.
// The stub `code` below is a shell script, so these tests don't run on Windows,
// where PowerShell would find the real code.cmd and install into VS Code.
const hasPwsh = process.platform !== 'win32' && spawnSync('pwsh', ['-NoProfile', '-Command', 'exit 0']).status === 0;

describe.skipIf(!hasPwsh)('install-windows-extensions.ps1', () => {
  // Runs a copy of the script next to the given manifest, with a stub `code`
  // that records each install instead of touching VS Code.
  function run(manifest: string | undefined) {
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
        ['-NoProfile', '-NonInteractive', '-File', join(dir, 'install-windows-extensions.ps1')],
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
