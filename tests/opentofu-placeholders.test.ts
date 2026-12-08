import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';

const REPO_ROOT = fileURLToPath(new URL('..', import.meta.url));
const OPENTOFU_DIR = 'infrastructure/proxmox/opentofu';
const FEATURE_PATHS = [
  OPENTOFU_DIR,
  '.tflint.hcl',
  '.github/workflows/opentofu.yml',
  'tasks/opentofu.yml',
  'scripts/check-opentofu-paths.ts',
  'tests/check-opentofu-paths.test.ts',
  'tests/opentofu-placeholders.test.ts',
];

const MAC_SHAPED = new RegExp(
  [
    String.raw`\b[0-9a-f]{2}([:-][0-9a-f]{2}){5}\b`,
    String.raw`\b[0-9a-f]{4}\.[0-9a-f]{4}\.[0-9a-f]{4}\b`,
    String.raw`\b[0-9a-f]{12}\b`,
  ].join('|'),
  'i'
);
const IPV4 = /\b(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})\b/g;
const DOCUMENTATION_RANGES = ['192.0.2.', '198.51.100.', '203.0.113.'];

function trackedOpenTofuFiles(): string[] {
  const result = spawnSync('git', ['ls-files', '-z', '--', ...FEATURE_PATHS], {
    cwd: REPO_ROOT,
    encoding: 'utf8',
  });
  if (result.status !== 0) {
    throw new Error(`git ls-files failed: ${result.stderr}`);
  }
  return result.stdout.split('\0').filter((path) => path.length > 0 && !path.endsWith('.terraform.lock.hcl'));
}

function nonDocumentationAddresses(text: string): string[] {
  return [...text.matchAll(IPV4)]
    .map((match) => match[0])
    .filter((address) => !DOCUMENTATION_RANGES.some((range) => address.startsWith(range)));
}

describe('placeholder detectors', () => {
  it('recognises MAC-shaped strings with colons or hyphens', () => {
    expect(MAC_SHAPED.test(['02', '00', '00', '00', '00', '0a'].join(':'))).toBe(true);
    expect(MAC_SHAPED.test(['02', '00', '00', '00', '00', '0A'].join('-'))).toBe(true);
    expect(MAC_SHAPED.test(['020a', '0000', '000a'].join('.'))).toBe(true);
    expect(MAC_SHAPED.test(['020a00', '00000a'].join(''))).toBe(true);
    expect(MAC_SHAPED.test('vm_id = 4101')).toBe(false);
    expect(MAC_SHAPED.test('actions/checkout@11d5960a326750d5838078e36cf38b85af677262')).toBe(false);
  });

  it('allows only documentation address ranges', () => {
    expect(nonDocumentationAddresses('gateway = "192.0.2.1", other = "203.0.113.9"')).toEqual([]);
    expect(nonDocumentationAddresses(['address = "10', '20', '30', '40/24"'].join('.'))).toEqual([
      ['10', '20', '30', '40'].join('.'),
    ]);
  });
});

describe('committed OpenTofu feature files', () => {
  const files = trackedOpenTofuFiles();

  it('include the module and its examples', () => {
    expect(files).toContain(`${OPENTOFU_DIR}/variables.tf`);
    expect(files).toContain(`${OPENTOFU_DIR}/examples/guests.tfvars.example`);
    expect(files).toContain('tasks/opentofu.yml');
  });

  it.each(files)('%s holds no MAC address', (path) => {
    expect(readFileSync(new URL(path, `file://${REPO_ROOT}/`), 'utf8')).not.toMatch(MAC_SHAPED);
  });

  it.each(files)('%s holds only documentation IPv4 addresses', (path) => {
    expect(nonDocumentationAddresses(readFileSync(new URL(path, `file://${REPO_ROOT}/`), 'utf8'))).toEqual([]);
  });
});
