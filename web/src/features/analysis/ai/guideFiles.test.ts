import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { buildFiles } from '../../../../scripts/gen-ai.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const snapshotDir = resolve(here, '../../../../public/sample-snapshot');
const files = buildFiles();
const csv = (name: string) => {
  const [head, ...lines] = readFileSync(resolve(snapshotDir, `${name}.csv`), 'utf8').trim().split('\n');
  const names = head!.split(',');
  return lines.map((l) => Object.fromEntries(l.split(',').map((v, i) => [names[i]!, v])));
};

describe('generated AI files', () => {
  it('produces the three public files', () => {
    expect(Object.keys(files).sort()).toEqual(['ai/schema.json', 'llms-full.txt', 'llms.txt']);
    expect(files['llms.txt']).toMatch(/^# .+\n\n> .+/);
    expect(files['llms.txt']).toContain('https://bird.bb-bbb.com/llms-full.txt');
    expect(() => JSON.parse(files['ai/schema.json']!)).not.toThrow();
  });

  for (const [name, content] of Object.entries(files)) {
    describe(name, () => {
      it('holds no coordinate pair', () => {
        expect(content).not.toMatch(/-?\d{1,3}\.\d{3,}\s*[,;]\s*-?\d{1,3}\.\d{3,}/);
        expect(content).not.toMatch(/"(?:lat|lon)":\s*-?\d/);
      });

      it('holds no identifier or coordinate from the sample snapshot', () => {
        for (const table of ['observations', 'nests', 'nest_visits', 'chicks']) {
          for (const row of csv(table)) {
            for (const key of ['obs_id', 'nest_id', 'visit_id', 'chick_id', 'observer_pid', 'ring_number']) {
              const value = row[key];
              if (value) expect(content, `${table}.${key}`).not.toContain(value);
            }
            for (const key of ['lat', 'lon']) if (row[key] && row[key]!.length > 5) expect(content, `${table}.${key}`).not.toContain(row[key]);
          }
        }
      });

      it('points to no public data download address', () => {
        expect(content).not.toMatch(/api-bird\.bb-bbb\.com\/snapshot/);
        expect(content).not.toMatch(/read_parquet\(/);
      });
    });
  }
});
