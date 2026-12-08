import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';

const inventoryPath = fileURLToPath(new URL('../docs/device-inventory.md', import.meta.url));

describe('device inventory table', () => {
  it('uses the same supported columns for every row', () => {
    const table = readFileSync(inventoryPath, 'utf8')
      .split('\n')
      .filter((line) => line.startsWith('|'));
    const rows = table.map((line) =>
      line
        .slice(1, -1)
        .split('|')
        .map((cell) => cell.trim())
    );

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
});
