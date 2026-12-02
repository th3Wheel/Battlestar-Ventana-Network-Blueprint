import { readFileSync } from 'node:fs';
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
