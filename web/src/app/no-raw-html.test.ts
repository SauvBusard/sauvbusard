import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';

const root = new URL('..', import.meta.url).pathname;
const marker = ['{', '@html'].join('');

function walk(dir: string): string[] {
  return readdirSync(dir).flatMap((name) => {
    const path = join(dir, name);
    return statSync(path).isDirectory() ? walk(path) : [path];
  });
}

describe('raw HTML', () => {
  it('is never rendered anywhere in web/src', () => {
    const offenders = walk(root).filter((f) => /\.(svelte|ts|js)$/.test(f) && readFileSync(f, 'utf8').includes(marker));
    expect(offenders).toEqual([]);
  });
});
