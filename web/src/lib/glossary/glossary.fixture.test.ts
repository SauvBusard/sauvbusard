import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import { GLOSSARY } from './glossary';

const fixture = JSON.parse(readFileSync(resolve(__dirname, '../../../../qa/fixtures/glossaire.json'), 'utf8'));

describe('glossary against the shared QA fixture', () => {
  it('is exactly the fixture', () => {
    expect(GLOSSARY).toEqual(fixture);
  });

  it('gives every list option a plain label that is not its code', () => {
    for (const [list, entries] of Object.entries(GLOSSARY.lists)) {
      for (const [code, entry] of Object.entries(entries)) {
        expect(entry.label, `${list}.${code}`).not.toBe(code);
        expect(entry.label.length, `${list}.${code}`).toBeGreaterThan(2);
      }
    }
  });
});
