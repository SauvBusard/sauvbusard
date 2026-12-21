import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';
import { describe, expect, it } from 'vitest';
import { routes } from './routes';

const src = new URL('../../', import.meta.url).pathname;
const adminDir = join(src, 'features/admin');

function walk(dir: string): string[] {
  return readdirSync(dir).flatMap((name) => {
    const path = join(dir, name);
    return statSync(path).isDirectory() ? walk(path) : [path];
  });
}

const sources = walk(src).filter((f) => /\.(svelte|ts)$/.test(f) && !f.endsWith('.test.ts'));
const specifier = /(?:from\s+|import\s*\(\s*|import\s+)['"]([^'"]+)['"]/g;

function imports(file: string): string[] {
  return [...readFileSync(file, 'utf8').matchAll(specifier)].map((m) => m[1]!);
}

describe('admin chunk', () => {
  it('guards every admin page behind the admin role', () => {
    const open = routes.filter((r) => r.access !== 'admin' && !r.redirect);
    expect(open).toEqual([]);
  });

  it('declares only lazily loaded pages in routes.ts', () => {
    const text = readFileSync(join(adminDir, 'routes.ts'), 'utf8');
    expect(text.match(/^import .*\.svelte'/gm)).toBeNull();
    const loads = text.match(/load:/g) ?? [];
    const lazy = text.match(/load: \(\) => import\('\.\/[A-Za-z]+\.svelte'\)/g) ?? [];
    expect(lazy.length).toBe(loads.length);
  });

  it('keeps the route table free of anything heavier than icons, types and test ids', () => {
    const external = imports(join(adminDir, 'routes.ts')).filter((s) => !s.startsWith('@lucide/svelte/icons/') && !['../../app/types', './testids'].includes(s) && !/^\.\/[A-Za-z]+\.svelte$/.test(s));
    expect(external).toEqual([]);
  });

  it('is imported from outside only through routes.ts and testids.ts', () => {
    const offenders: string[] = [];
    for (const file of sources) {
      if (file.startsWith(adminDir + '/')) continue;
      if (/features\/moderation\/(ReportsPage|reports\/)/.test(file)) continue;
      for (const spec of imports(file)) {
        if (!spec.startsWith('.')) continue;
        const target = join(file, '..', spec);
        const rel = relative(adminDir, target);
        if (rel.startsWith('..')) continue;
        if (!/^(routes|testids)(\.ts)?$/.test(rel)) offenders.push(`${relative(src, file)} -> ${spec}`);
      }
    }
    expect(offenders).toEqual([]);
  });

  it('does not let the shell statically import admin pages', () => {
    const shell = sources.filter((f) => f.startsWith(join(src, 'app') + '/') || f.endsWith('App.svelte') || f.endsWith('main.ts'));
    const offenders = shell.flatMap((f) => imports(f).filter((s) => /features\/admin\/(?!routes$|testids$)/.test(s)).map((s) => `${relative(src, f)} -> ${s}`));
    expect(offenders).toEqual([]);
  });
});
