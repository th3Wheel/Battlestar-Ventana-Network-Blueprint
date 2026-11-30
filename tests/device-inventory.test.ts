import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';

const inventoryPath = fileURLToPath(new URL('../docs/device-inventory.md', import.meta.url));
const macParserPath = fileURLToPath(new URL('../scripts/lib/inventory-macs.awk', import.meta.url));

const MAC_PATTERN = /^([0-9A-F]{2}:){5}[0-9A-F]{2}$/i;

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
  it('uses the same supported columns for every row', () => {
    const rows = readRows(readFileSync(inventoryPath, 'utf8'));

    expect(rows[0]).toEqual([
      'Device Name',
      'Type',
      'Location',
      'Current IP address',
      'MAC Address',
      'Asset ID',
      'Notes',
    ]);
    expect(rows.every((row) => row.length === rows[0].length)).toBe(true);
    expect(rows[1].every((cell) => /^-+$/.test(cell))).toBe(true);
  });

  it('holds only blank cells or colon-separated MACs in the MAC Address column', () => {
    const rows = readRows(readFileSync(inventoryPath, 'utf8'));
    const macColumn = rows[0].indexOf('MAC Address');

    const badCells = rows
      .slice(2)
      .map((row) => row[macColumn])
      .filter((cell) => cell !== '' && !MAC_PATTERN.test(cell));
    expect(badCells).toEqual([]);
  });

  it('can be read by the Fing check parser', () => {
    const result = parseMacs(readFileSync(inventoryPath, 'utf8'));

    expect(result.status).toBe(0);
    expect(result.stderr).toBe('');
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
