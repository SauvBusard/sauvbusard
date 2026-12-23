import { cp, mkdir, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { createServer as createHttpServer, type Server } from 'node:http';
import type { AddressInfo } from 'node:net';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { Client } from '@modelcontextprotocol/client';
import { InMemoryTransport } from '@modelcontextprotocol/server';
import type { Config } from '../src/config.js';
import { createServer } from '../src/server.js';

const here = dirname(fileURLToPath(import.meta.url));
export const SAMPLE = resolve(here, '../../web/public/sample-snapshot');
export const MCP_ROOT = resolve(here, '..');

export const TOKEN = `sbp_${'A'.repeat(43)}`;
export const OTHER_TOKEN = `sbp_${'B'.repeat(43)}`;
export const INACTIVE_TOKEN = `sbp_${'C'.repeat(43)}`;

export interface Origin {
  url: string;
  root: string;
  hits: { path: string; status: number; conditional: boolean; authorization: string | undefined }[];
  valid: Set<string>;
  inactive: Map<string, string>;
  throttle: { remaining: number; retryAfter: string | undefined };
  close(): Promise<void>;
}

export async function startOrigin(root: string): Promise<Origin> {
  const hits: Origin['hits'] = [];
  const valid = new Set([TOKEN]);
  const inactive = new Map([[INACTIVE_TOKEN, 'account_pending']]);
  const throttle: Origin['throttle'] = { remaining: 0, retryAfter: undefined };
  const server: Server = createHttpServer((request, response) => {
    void (async () => {
      const path = decodeURIComponent(new URL(request.url ?? '/', 'http://x').pathname);
      const conditional = request.headers['if-none-match'] !== undefined;
      const authorization = request.headers.authorization;
      if (path.startsWith('/snapshot/')) {
        const presented = authorization?.startsWith('Bearer ') ? authorization.slice(7) : '';
        const reject = (status: number, code: string, headers: Record<string, string> = {}) => {
          hits.push({ path, status, conditional, authorization });
          response
            .writeHead(status, { 'content-type': 'application/problem+json', ...headers })
            .end(JSON.stringify({ type: 'about:blank', title: code, status, code }));
        };
        if (inactive.has(presented)) return reject(403, inactive.get(presented)!);
        if (!valid.has(presented)) return reject(401, 'unauthorized');
        if (throttle.remaining > 0) {
          throttle.remaining -= 1;
          return reject(429, 'rate_limited', throttle.retryAfter === undefined ? {} : { 'retry-after': throttle.retryAfter });
        }
      }
      try {
        const body = await readFile(join(root, path));
        const etag = `"${createHash('sha256').update(body).digest('hex')}"`;
        if (request.headers['if-none-match'] === etag) {
          hits.push({ path, status: 304, conditional, authorization });
          response.writeHead(304, { etag }).end();
          return;
        }
        hits.push({ path, status: 200, conditional, authorization });
        response.writeHead(200, { etag, 'content-length': body.length, 'content-type': 'application/octet-stream' }).end(body);
      } catch {
        hits.push({ path, status: 404, conditional, authorization });
        response.writeHead(404).end('not found');
      }
    })();
  });
  await new Promise<void>((done) => server.listen(0, '127.0.0.1', done));
  const { port } = server.address() as AddressInfo;
  return {
    url: `http://127.0.0.1:${port}`,
    root,
    hits,
    valid,
    inactive,
    throttle,
    close: () => new Promise<void>((done) => server.close(() => done())),
  };
}

export async function makeSite(options: { guide?: string; schema?: unknown } = {}): Promise<{ origin: Origin; cleanup(): Promise<void> }> {
  const root = await mkdtemp(join(tmpdir(), 'sauvbusard-mcp-origin-'));
  await cp(SAMPLE, join(root, 'snapshot'), { recursive: true });
  await mkdir(join(root, 'site', 'ai'), { recursive: true });
  if (options.guide !== undefined) await writeFile(join(root, 'site', 'llms-full.txt'), options.guide);
  if (options.schema !== undefined) await writeFile(join(root, 'site', 'ai', 'schema.json'), JSON.stringify(options.schema));
  const origin = await startOrigin(root);
  return {
    origin,
    cleanup: async () => {
      await origin.close();
      await rm(root, { recursive: true, force: true });
    },
  };
}

export async function tempDir(): Promise<string> {
  return mkdtemp(join(tmpdir(), 'sauvbusard-mcp-cache-'));
}

export function configFor(origin: Origin, cacheDir: string, overrides: Partial<Config> = {}): Config {
  return {
    snapshotUrl: `${origin.url}/snapshot/`,
    siteUrl: `${origin.url}/site`,
    cacheDir,
    offline: false,
    memoryLimit: '512MB',
    threads: 2,
    queryTimeoutMs: 30000,
    fetchTimeoutMs: 5000,
    token: TOKEN,
    allowCoordinates: false,
    maxCacheAgeMs: 7 * 86_400_000,
    purge: false,
    ...overrides,
  };
}

export interface Session {
  client: Client;
  runtime: ReturnType<typeof createServer>['runtime'];
  call(name: string, args?: Record<string, unknown>): Promise<{ isError: boolean; text: string; data: any }>;
  close(): Promise<void>;
}

export async function connect(config: Config): Promise<Session> {
  const { server, runtime } = createServer(config);
  const [clientSide, serverSide] = InMemoryTransport.createLinkedPair();
  const client = new Client({ name: 'test', version: '0.0.0' });
  await Promise.all([server.connect(serverSide), client.connect(clientSide)]);
  return {
    client,
    runtime,
    async call(name, args = {}) {
      const result = (await client.callTool({ name, arguments: args })) as { isError?: boolean; content: { type: string; text: string }[]; structuredContent?: unknown };
      return { isError: result.isError === true, text: result.content.map((c) => c.text).join('\n'), data: result.structuredContent };
    },
    async close() {
      await client.close();
      runtime.close();
    },
  };
}
