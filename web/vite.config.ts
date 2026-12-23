import { svelte } from '@sveltejs/vite-plugin-svelte';
import { rmSync } from 'node:fs';
import { join } from 'node:path';
import { defineConfig, loadEnv, type Plugin } from 'vite';

const VENDOR_CHUNKS: [RegExp, string][] = [
  [/node_modules\/maplibre-gl\//, 'vendor-map'],
  [/node_modules\/(@observablehq\/plot|d3-[a-z-]+|internmap|interval-tree-1d|isoformat|binary-search-bounds)\//, 'vendor-charts'],
  [/node_modules\/(codemirror|@codemirror\/[a-z-]+|@lezer\/[a-z-]+|style-mod|w3c-keyname|crelt)\//, 'vendor-sql-editor'],
  [/node_modules\/mediabunny\//, 'vendor-mediabunny'],
  [/node_modules\/@duckdb\//, 'vendor-duckdb'],
];

function withoutSampleData(): Plugin {
  return {
    name: 'without-sample-data',
    apply: 'build',
    writeBundle(options) {
      if (options.dir) rmSync(join(options.dir, 'sample-snapshot'), { recursive: true, force: true });
    },
  };
}

const AI_FILES: Record<string, string> = {
  '/llms.txt': 'text/plain; charset=utf-8',
  '/llms-full.txt': 'text/plain; charset=utf-8',
  '/ai/schema.json': 'application/json',
};

function aiFilesHeaders(base: string): Plugin {
  const middleware = (req: { url?: string }, res: { setHeader(k: string, v: string): void }, next: () => void) => {
    const path = (req.url ?? '').split('?')[0]!;
    const type = AI_FILES[base === '/' ? path : path.replace(base.replace(/\/$/, ''), '')];
    if (type) {
      res.setHeader('Content-Type', type);
      res.setHeader('Access-Control-Allow-Origin', '*');
    }
    next();
  };
  return {
    name: 'ai-files-headers',
    configureServer: (server) => void server.middlewares.use(middleware),
    configurePreviewServer: (server) => void server.middlewares.use(middleware),
  };
}

export default defineConfig(({ mode, command }) => {
  const env = loadEnv(mode, process.cwd(), 'VITE_');
  if (command === 'build' && !env.VITE_SNAPSHOT_URL) throw new Error('VITE_SNAPSHOT_URL est obligatoire pour construire le site : le snapshot n’est servi qu’aux membres par l’API.');
  const raw = env.VITE_BASE ?? '/';
  const base = raw.endsWith('/') ? raw : `${raw}/`;
  return {
    base,
    plugins: [svelte(), withoutSampleData(), aiFilesHeaders(base)],
    optimizeDeps: { exclude: ['@duckdb/duckdb-wasm'] },
    build: {
      manifest: true,
      chunkSizeWarningLimit: 2500,
      rollupOptions: {
        output: {
          manualChunks(id: string) {
            return VENDOR_CHUNKS.find(([re]) => re.test(id))?.[1];
          },
        },
      },
    },
    test: {
      environment: 'node',
      projects: [
        { extends: true, test: { name: 'unit', include: ['src/**/*.test.ts'], exclude: ['src/**/*.duckdb.test.ts', 'node_modules/**'] } },
        { extends: true, test: { name: 'duckdb', include: ['src/**/*.duckdb.test.ts'], testTimeout: 180_000, hookTimeout: 180_000 } },
      ],
    },
  };
});
