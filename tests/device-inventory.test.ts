import { spawnSync } from 'node:child_process';
import {
  closeSync,
  constants,
  existsSync,
  fstatSync,
  mkdirSync,
  mkdtempSync,
  openSync,
  readdirSync,
  readFileSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';

const inventoryPath = fileURLToPath(new URL('../docs/device-inventory.md', import.meta.url));
const shadowExamplePath = fileURLToPath(new URL('../docs/device-inventory.shadow.example.md', import.meta.url));
const macParserPath = fileURLToPath(new URL('../scripts/lib/inventory-macs.awk', import.meta.url));
const checkScriptPath = fileURLToPath(new URL('../scripts/fing-inventory-check.sh', import.meta.url));
const repoRoot = fileURLToPath(new URL('..', import.meta.url));

// Anything shaped like a MAC address, with ":", "-" or "." separators.
const ANY_MAC = /\b(?:[0-9A-F]{2}[:-]){5}[0-9A-F]{2}\b|\b(?:[0-9A-F]{4}\.){2}[0-9A-F]{4}\b/gi;
// RFC 7042 documentation range for EUI-48: 00:00:5E:00:53:00 to 00:00:5E:00:53:FF.
const DOCUMENTATION_MAC = /^00:00:5E:00:53:[0-9A-F]{2}$/i;

const readRows = (markdown: string): string[][] =>
  markdown
    .split('\n')
    .filter((line) => line.startsWith('|'))
    .map((line) =>
      line
        .slice(1, -1)
        .split('|')
        .map((cell) => cell.trim())
    );

// Runs the parser that scripts/fing-inventory-check.sh uses on a table given as text.
const parseMacs = (markdown: string) => spawnSync('awk', ['-f', macParserPath], { input: markdown, encoding: 'utf8' });

describe('device inventory table', () => {
  it('uses the same supported columns for every row, with no MAC column', () => {
    const rows = readRows(readFileSync(inventoryPath, 'utf8'));

    expect(rows[0]).toEqual(['Device Name', 'Type', 'Location', 'Current IP address', 'Asset ID', 'Notes']);
    expect(rows.every((row) => row.length === rows[0].length)).toBe(true);
    expect(rows[1].every((cell) => /^-+$/.test(cell))).toBe(true);
  });

  it('holds no MAC addresses anywhere, because this repository is public', () => {
    expect(readFileSync(inventoryPath, 'utf8').match(ANY_MAC)).toBeNull();
  });
});

describe('device inventory shadow file template', () => {
  it('can be read by the Fing check parser', () => {
    const result = parseMacs(readFileSync(shadowExamplePath, 'utf8'));

    expect(result.status).toBe(0);
    expect(result.stderr).toBe('');
    expect(result.stdout).not.toBe('');
  });

  it('uses only documentation-range MACs, never real ones', () => {
    const macs = readFileSync(shadowExamplePath, 'utf8').match(ANY_MAC) ?? [];

    expect(macs.length).toBeGreaterThan(0);
    expect(macs.filter((mac) => !DOCUMENTATION_MAC.test(mac))).toEqual([]);
  });

  it('uses only the placeholder device names from the public table', () => {
    const publicNames = new Set(
      readRows(readFileSync(inventoryPath, 'utf8'))
        .slice(2)
        .map((row) => row[0])
    );
    const templateNames = readRows(readFileSync(shadowExamplePath, 'utf8'))
      .slice(2)
      .map((row) => row[0]);

    expect(templateNames.filter((name) => !publicNames.has(name))).toEqual([]);
  });
});

describe('Fing check shadow file guard', () => {
  // Runs the check with a dummy key and with the repo's own .env switched off, so a developer's
  // real settings can't change the result. Every case below must stop before Fing is called,
  // so no network access is needed.
  const runCheck = (env: Record<string, string>) =>
    spawnSync('bash', [checkScriptPath], {
      cwd: repoRoot,
      encoding: 'utf8',
      env: {
        PATH: process.env.PATH ?? '',
        HOME: mkdtempSync(join(tmpdir(), 'fing-home-')),
        FING_API_KEY: 'dummy',
        FING_BASE_URL: 'http://127.0.0.1:9/1',
        FING_ENV_FILE: '/dev/null',
        ...env,
      },
    });

  it('refuses a shadow file that git tracks', () => {
    const result = runCheck({ DEVICE_INVENTORY_SHADOW: shadowExamplePath });

    expect(result.status).toBe(1);
    expect(result.stderr).toContain('tracked by git');
  });

  it('refuses a shadow file inside the repository that git does not ignore', () => {
    const result = runCheck({ DEVICE_INVENTORY_SHADOW: join(repoRoot, 'docs', 'my-real-macs.md') });

    expect(result.status).toBe(1);
    expect(result.stderr).toContain('not ignored by git');
  });

  it('refuses a snapshot folder inside the repository that git does not ignore', () => {
    const result = runCheck({ FING_SNAPSHOTS_DIR: join(repoRoot, 'docs', 'fing-snapshots-test') });

    expect(result.status).toBe(1);
    expect(result.stderr).toContain('Fing snapshot folder');
    expect(result.stderr).toContain('not ignored by git');
  });

  it('refuses a snapshot folder that reaches into the repository through ..', () => {
    const result = runCheck({
      FING_SNAPSHOTS_DIR: `/no-such-folder-for-fing-test/..${repoRoot}/docs/fing-snapshots-test`,
    });

    expect(result.status).toBe(1);
    expect(result.stderr).toContain('Fing snapshot folder');
    expect(result.stderr).toContain('not ignored by git');
  });

  it('refuses a snapshot folder that git tracks', () => {
    const result = runCheck({ FING_SNAPSHOTS_DIR: join(repoRoot, 'docs') });

    expect(result.status).toBe(1);
    expect(result.stderr).toContain('Fing snapshot folder');
    expect(result.stderr).toContain('tracked by git');
  });

  it('refuses a shadow file outside the repository that links to one inside it', () => {
    const dir = mkdtempSync(join(tmpdir(), 'fing-link-'));
    const link = join(dir, 'device-inventory.local.md');
    symlinkSync(join(repoRoot, 'docs', 'linked-real-macs-test.md'), link);

    const result = runCheck({ DEVICE_INVENTORY_SHADOW: link });

    expect(result.status).toBe(1);
    expect(result.stderr).toContain('not ignored by git');
  });

  it('accepts a shadow file inside the repository when git ignores it', () => {
    const result = runCheck({ DEVICE_INVENTORY_SHADOW: join(repoRoot, 'docs', 'device-inventory.local.md') });

    expect(result.status).toBe(1);
    expect(result.stderr).toContain('no device inventory shadow file');
    expect(result.stderr).not.toContain('could be committed');
  });

  it('reads a quoted path from the env file', () => {
    const dir = mkdtempSync(join(tmpdir(), 'fing-env-'));
    const envFile = join(dir, '.env');
    const shadow = join(dir, 'missing-shadow.local.md');
    writeFileSync(envFile, `DEVICE_INVENTORY_SHADOW="${shadow}"\n`);

    const result = runCheck({ FING_ENV_FILE: envFile });

    expect(result.status).toBe(1);
    expect(result.stderr).toContain(`no device inventory shadow file at ${shadow}.`);
  });

  it('expands ~/ in a path from the env file', () => {
    const dir = mkdtempSync(join(tmpdir(), 'fing-env-'));
    const envFile = join(dir, '.env');
    const home = mkdtempSync(join(tmpdir(), 'fing-home-'));
    writeFileSync(envFile, 'DEVICE_INVENTORY_SHADOW=~/inventory/shadow.local.md\n');

    const result = runCheck({ FING_ENV_FILE: envFile, HOME: home });

    expect(result.status).toBe(1);
    expect(result.stderr).toContain(`no device inventory shadow file at ${home}/inventory/shadow.local.md.`);
  });

  it('reads an env file with CRLF endings, export prefixes and trailing comments', () => {
    const dir = mkdtempSync(join(tmpdir(), 'fing-env-'));
    const envFile = join(dir, '.env');
    writeFileSync(
      envFile,
      'export FING_API_KEY=from-file\r\nDEVICE_INVENTORY_SHADOW=shadow.local.md # private copy\r\n'
    );

    const result = runCheck({ FING_ENV_FILE: envFile, FING_API_KEY: '' });

    expect(result.status).toBe(1);
    expect(result.stderr).not.toContain('FING_API_KEY not set');
    expect(result.stderr).toContain(`no device inventory shadow file at ${join(dir, 'shadow.local.md')}.`);
  });

  it('passes the exact API key from a quoted env file value with a trailing comment', () => {
    const dir = mkdtempSync(join(tmpdir(), 'fing-env-'));
    const bin = mkdtempSync(join(tmpdir(), 'fing-bin-'));
    // A stand-in for curl that prints its arguments and fails, so no network is used.
    writeFileSync(join(bin, 'curl'), '#!/usr/bin/env bash\nprintf "curl-arg:%s\\n" "$@" >&2\nexit 1\n', {
      mode: 0o755,
    });
    writeFileSync(join(dir, 'shadow.local.md'), readFileSync(shadowExamplePath, 'utf8'));
    const envFile = join(dir, '.env');
    writeFileSync(
      envFile,
      'export FING_API_KEY="from-file" # note\r\nDEVICE_INVENTORY_SHADOW="shadow.local.md" # mine\r\nFING_SNAPSHOTS_DIR=snaps\r\n'
    );

    const result = runCheck({ FING_ENV_FILE: envFile, FING_API_KEY: '', PATH: `${bin}:${process.env.PATH ?? ''}` });

    expect(result.stderr).toContain('curl-arg:http://127.0.0.1:9/1/devices?auth=from-file\n');
    expect(result.stderr).toContain('Could not reach Fing API');
  });

  // A stand-in for curl that prints this Fing response, so the check runs to the end offline.
  const fakeFing = (response: unknown) => {
    const bin = mkdtempSync(join(tmpdir(), 'fing-bin-'));
    const body = join(bin, 'response.json');
    writeFileSync(body, JSON.stringify(response));
    writeFileSync(join(bin, 'curl'), `#!/usr/bin/env bash\ncat '${body}'\n`, { mode: 0o755 });
    return `${bin}:${process.env.PATH ?? ''}`;
  };
  const privateShadow = () => {
    const shadow = join(mkdtempSync(join(tmpdir(), 'fing-shadow-')), 'device-inventory.local.md');
    writeFileSync(shadow, readFileSync(shadowExamplePath, 'utf8'));
    return shadow;
  };

  it("refuses a snapshot file that links into the repository, and doesn't write through it", () => {
    const snapshots = mkdtempSync(join(tmpdir(), 'fing-snaps-'));
    const target = join(repoRoot, 'docs', 'linked-snapshot-test.json');
    const today = new Date().toISOString().slice(0, 10);
    symlinkSync(target, join(snapshots, `fing-${today}.json`));

    const result = runCheck({
      DEVICE_INVENTORY_SHADOW: privateShadow(),
      FING_SNAPSHOTS_DIR: snapshots,
      PATH: fakeFing({ devices: [] }),
    });

    expect(result.status).toBe(1);
    expect(result.stderr).toContain('Fing snapshot file');
    expect(result.stderr).toContain('not ignored by git');
    expect(existsSync(target)).toBe(false);
  });

  it("replaces a symlink at today's snapshot name instead of writing through it", () => {
    // A link that passes the checks (it points outside the repository) stands in for one
    // swapped in after them: the snapshot must replace the link, not follow it.
    const snapshots = mkdtempSync(join(tmpdir(), 'fing-snaps-'));
    const elsewhere = mkdtempSync(join(tmpdir(), 'fing-elsewhere-'));
    const fileTarget = join(elsewhere, 'target.json');
    const dirTarget = join(elsewhere, 'folder');
    mkdirSync(dirTarget);
    const today = new Date().toISOString().slice(0, 10);
    const snapshot = join(snapshots, `fing-${today}.json`);

    for (const target of [fileTarget, dirTarget]) {
      rmSync(snapshot, { force: true });
      symlinkSync(target, snapshot);

      runCheck({
        DEVICE_INVENTORY_SHADOW: privateShadow(),
        FING_SNAPSHOTS_DIR: snapshots,
        PATH: fakeFing({ devices: [] }),
      });

      // O_NOFOLLOW makes the open fail if the snapshot is still a symlink; reading through the
      // same descriptor means the file checked is the file read.
      const fd = openSync(snapshot, constants.O_RDONLY | constants.O_NOFOLLOW);
      try {
        expect(fstatSync(fd).isFile()).toBe(true);
        expect(JSON.parse(readFileSync(fd, 'utf8'))).toEqual({ devices: [] });
      } finally {
        closeSync(fd);
      }
    }
    expect(existsSync(fileTarget)).toBe(false);
    expect(readdirSync(dirTarget)).toEqual([]);
    expect(readdirSync(snapshots)).toEqual([`fing-${today}.json`]);
  });

  it('refuses a snapshot folder inside the repository that links out of it', () => {
    const link = join(repoRoot, 'docs', 'fing-snapshots-link-test');
    symlinkSync(mkdtempSync(join(tmpdir(), 'fing-snaps-')), link);
    try {
      const result = runCheck({ FING_SNAPSHOTS_DIR: link });

      expect(result.status).toBe(1);
      expect(result.stderr).toContain('Fing snapshot folder');
      expect(result.stderr).toContain('not ignored by git');
    } finally {
      rmSync(link);
    }
  });

  it('names Fing devices that have no MAC address instead of dropping them', () => {
    const result = runCheck({
      DEVICE_INVENTORY_SHADOW: privateShadow(),
      FING_SNAPSHOTS_DIR: mkdtempSync(join(tmpdir(), 'fing-snaps-')),
      PATH: fakeFing({
        devices: [
          { name: 'Printer-01', ip: ['192.0.2.10'], hwAddress: '' },
          { name: 'Server-01', hwAddress: '00:00:5E:00:53:05' },
          { name: 'Mystery-01', mac: 'not-a-mac' },
        ],
      }),
    });

    expect(result.stderr).toContain('devices with no MAC address');
    expect(result.stderr).toContain('Printer-01 192.0.2.10');
    expect(result.stderr).toContain("values that aren't MAC addresses");
    expect(result.stderr).toContain('not-a-mac');
  });

  it('explains how to create the shadow file when it is missing', () => {
    const result = runCheck({});

    expect(result.status).toBe(1);
    expect(result.stderr).toContain('device-inventory.shadow.example.md');
  });
});

describe('inventory MAC parser', () => {
  it('finds the MAC column by its header and normalizes to uppercase', () => {
    const table = [
      '| Device Name | Notes | MAC Address       |',
      '|-------------|-------|-------------------|',
      '| Switch-01   | core  | aa:bb:cc:dd:ee:ff |',
      '| Printer-01  |       |                   |',
    ].join('\n');

    const result = parseMacs(table);

    expect(result.status).toBe(0);
    expect(result.stdout).toBe('AA:BB:CC:DD:EE:FF\tSwitch-01\n');
  });

  it('fails loudly when the table has no MAC Address column', () => {
    const table = ['| Device Name | Type   |', '|-------------|--------|', '| Switch-01   | Switch |'].join('\n');

    const result = parseMacs(table);

    expect(result.status).toBe(2);
    expect(result.stdout).toBe('');
    expect(result.stderr).toContain('MAC Address');
  });

  it('fails loudly when there is no table at all', () => {
    const result = parseMacs('# Device Inventory\n\nNo table yet.\n');

    expect(result.status).toBe(2);
    expect(result.stderr).toContain('no device inventory table');
  });

  it('accepts dashed and dotted MACs and prints them colon-separated', () => {
    const table = [
      '| Device Name | MAC Address       |',
      '|-------------|-------------------|',
      '| Switch-01   | aa-bb-cc-dd-ee-01 |',
      '| Router-01   | aabb.ccdd.ee02    |',
    ].join('\n');

    const result = parseMacs(table);

    expect(result.status).toBe(0);
    expect(result.stdout).toBe('AA:BB:CC:DD:EE:01\tSwitch-01\nAA:BB:CC:DD:EE:02\tRouter-01\n');
  });

  it('fails loudly on a MAC with mixed separators', () => {
    const table = ['| Device Name | MAC Address       |', '|---|---|', '| Switch-01   | aa.bb-cc:dd-ee:01 |'].join(
      '\n'
    );

    const result = parseMacs(table);

    expect(result.status).toBe(2);
    expect(result.stderr).toContain('is not a MAC address');
  });

  it('fails loudly when the table has no separator row', () => {
    const table = ['| Device Name | MAC Address       |', '| Switch-01   | aa:bb:cc:dd:ee:01 |'].join('\n');

    const result = parseMacs(table);

    expect(result.status).toBe(2);
    expect(result.stderr).toContain('no separator row');
  });

  it('fails loudly when the table is only a header row', () => {
    const atEnd = parseMacs('| Device Name | MAC Address |\n');
    const beforeText = parseMacs('| Device Name | MAC Address |\n\nMore notes.\n');

    for (const result of [atEnd, beforeText]) {
      expect(result.status).toBe(2);
      expect(result.stdout).toBe('');
      expect(result.stderr).toContain('no separator row');
    }
  });

  it('warns about a row with no MAC Address cell instead of dropping it silently', () => {
    const table = [
      '| Device Name | MAC Address       |',
      '|---|---|',
      '| Switch-01',
      '| Router-01 | aa:bb:cc:dd:ee:02 |',
    ].join('\n');

    const result = parseMacs(table);

    expect(result.status).toBe(0);
    expect(result.stderr).toContain('WARNING: skipping a row with no MAC Address cell');
    expect(result.stdout).toBe('AA:BB:CC:DD:EE:02\tRouter-01\n');
  });

  it('reads the MAC from a row that has no trailing pipe', () => {
    const table = ['| Device Name | MAC Address |', '|---|---|', '| Switch-01 | aa:bb:cc:dd:ee:01'].join('\n');

    const result = parseMacs(table);

    expect(result.status).toBe(0);
    expect(result.stderr).toBe('');
    expect(result.stdout).toBe('AA:BB:CC:DD:EE:01\tSwitch-01\n');
  });

  it('finds the MAC column when the header row has no trailing pipe', () => {
    const table = ['| Device Name | MAC Address', '|---|---|', '| Switch-01 | 00:00:5e:00:53:01 |'].join('\n');

    const result = parseMacs(table);

    expect(result.status).toBe(0);
    expect(result.stdout).toBe('00:00:5E:00:53:01\tSwitch-01\n');
  });

  it('fails loudly on a MAC cell that is not a MAC', () => {
    const table = ['| Device Name | MAC Address |', '|---|---|', '| Switch-01 | aa:bb:cc |'].join('\n');

    const result = parseMacs(table);

    expect(result.status).toBe(2);
    expect(result.stderr).toContain('Switch-01');
  });

  it('fails loudly when one MAC is listed on two rows', () => {
    const table = [
      '| Device Name | MAC Address       |',
      '|-------------|-------------------|',
      '| Switch-01   | AA:BB:CC:DD:EE:01 |',
      '| Switch-02   | aa-bb-cc-dd-ee-01 |',
    ].join('\n');

    const result = parseMacs(table);

    expect(result.status).toBe(2);
    expect(result.stderr).toContain('Switch-01');
    expect(result.stderr).toContain('Switch-02');
  });

  it('reads only the first table in the file', () => {
    const markdown = [
      '| Device Name | MAC Address       |',
      '|-------------|-------------------|',
      '| Switch-01   | AA:BB:CC:DD:EE:01 |',
      '',
      '| VLAN | Name | Gateway MAC       |',
      '|------|------|-------------------|',
      '| 10   | IoT  | 11:22:33:44:55:66 |',
    ].join('\n');

    const result = parseMacs(markdown);

    expect(result.status).toBe(0);
    expect(result.stdout).toBe('AA:BB:CC:DD:EE:01\tSwitch-01\n');
  });
});
