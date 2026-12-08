import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';

const REPO_ROOT = fileURLToPath(new URL('..', import.meta.url));
const OPENTOFU_DIR = 'infrastructure/proxmox/opentofu';

const MAC_SHAPED = /\b[0-9a-f]{2}([:-][0-9a-f]{2}){5}\b/i;
const IPV4 = /\b(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})\b/g;
const DOCUMENTATION_RANGES = ['192.0.2.', '198.51.100.', '203.0.113.'];

function trackedOpenTofuFiles(): string[] {
  const result = spawnSync('git', ['ls-files', '-z', '--', OPENTOFU_DIR], {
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
    expect(MAC_SHAPED.test('vm_id = 4101')).toBe(false);
  });

  it('allows only documentation address ranges', () => {
    expect(nonDocumentationAddresses('gateway = "192.0.2.1", other = "203.0.113.9"')).toEqual([]);
    expect(nonDocumentationAddresses(['address = "10', '20', '30', '40/24"'].join('.'))).toEqual(['10.20.30.40']);
  });
});

describe('committed OpenTofu files', () => {
  const files = trackedOpenTofuFiles();

  it('include the module and its examples', () => {
    expect(files).toContain(`${OPENTOFU_DIR}/variables.tf`);
    expect(files).toContain(`${OPENTOFU_DIR}/examples/guests.tfvars.example`);
  });

  it.each(files)('%s holds no MAC address', (path) => {
    expect(readFileSync(new URL(path, `file://${REPO_ROOT}/`), 'utf8')).not.toMatch(MAC_SHAPED);
  });

  it.each(files)('%s holds only documentation IPv4 addresses', (path) => {
    expect(nonDocumentationAddresses(readFileSync(new URL(path, `file://${REPO_ROOT}/`), 'utf8'))).toEqual([]);
  });
});
