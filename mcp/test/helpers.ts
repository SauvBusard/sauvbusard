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

type Rec = Record<string, any>;

export interface ApiHit {
  method: string;
  path: string;
  ifMatch: string | undefined;
  authorization: string | undefined;
  body: Rec | null;
}

export interface FakeApi {
  writers: Set<string>;
  store: Map<string, Rec>;
  hits: ApiHit[];
  force: { status: number; body: Rec; headers?: Record<string, string> } | null;
}

const KINDS: Record<string, string> = { observations: 'observation', nests: 'nest', 'nest-visits': 'nest_visit', 'nest-chicks': 'nest_chick' };

function stampAfter(previous: string): string {
  return new Date(Math.max(Date.now(), Date.parse(previous) + 1)).toISOString();
}

function handleApi(api: FakeApi, method: string, url: URL, presented: string, body: Rec | null): { status: number; body?: unknown; headers?: Record<string, string> } {
  if (api.force) return { status: api.force.status, body: api.force.body, headers: api.force.headers };
  const parts = url.pathname.replace(/^\/api\/v1\//, '').split('/');
  const visible = (r: Rec | undefined) => (r && !r.deleted_at ? r : undefined);
  const withEtag = (r: Rec, status = 200) => ({ status, body: r, headers: { etag: `"${r.updated_at}"` } });
  const missing = { status: 404, body: { code: 'not_found' } };
  if (method === 'GET') {
    if (parts.length === 1) {
      const kind = KINDS[parts[0]!]!;
      const items = [...api.store.values()].filter((r) => r.kind === kind && !r.deleted_at && (url.searchParams.get('mine') !== 'true' || r.author_id === 'me'));
      const q = url.searchParams.get('q');
      return { status: 200, body: { items: items.filter((r) => !q || String(r.local_code ?? '').includes(q)), next_cursor: null } };
    }
    if (parts.length === 3) {
      const kind = parts[2] === 'visits' ? 'nest_visit' : 'nest_chick';
      return { status: 200, body: [...api.store.values()].filter((r) => r.kind === kind && r.nest_id === parts[1] && !r.deleted_at) };
    }
    const record = visible(api.store.get(parts[1]!));
    if (!record) return missing;
    if (record.kind === 'nest') {
      const children = (kind: string) => [...api.store.values()].filter((r) => r.kind === kind && r.nest_id === record.id && !r.deleted_at);
      return withEtag({ ...record, visits: children('nest_visit'), chicks: children('nest_chick') });
    }
    return withEtag(record);
  }
  if (!api.writers.has(presented)) return { status: 403, body: { code: 'token_scope_insufficient' } };
  if (parts[0] === 'trash') {
    const record = api.store.get(parts[2]!);
    if (!record || !record.deleted_at || record.kind !== parts[1]) return missing;
    record.deleted_at = null;
    return { status: 204 };
  }
  if (method === 'POST') {
    const kind = parts.length === 3 ? (parts[2] === 'visits' ? 'nest_visit' : 'nest_chick') : KINDS[parts[0]!]!;
    if (body?.breeding_index !== undefined && (body.breeding_index < 0 || body.breeding_index > 9)) return { status: 422, body: { code: 'validation', errors: [{ field: 'breeding_index', message: '0 to 9' }] } };
    const record = { ...body, kind, author_id: 'me', updated_at: new Date().toISOString() };
    api.store.set(String(body!.id), record);
    return withEtag(record, 201);
  }
  const record = visible(api.store.get(parts[1]!));
  if (!record) return missing;
  if (method === 'DELETE') {
    record.deleted_at = new Date().toISOString();
    return { status: 204 };
  }
  if (method === 'PUT') {
    const ifMatch = api.hits.at(-1)?.ifMatch;
    if (ifMatch && ifMatch !== `"${record.updated_at}"`) return { status: 412, body: { code: 'stale', server_record: record } };
    if (body?.breeding_index !== undefined && (body.breeding_index < 0 || body.breeding_index > 9)) return { status: 422, body: { code: 'validation', errors: [{ field: 'breeding_index', message: '0 to 9' }] } };
    Object.assign(record, body, { updated_at: stampAfter(record.updated_at) });
    return withEtag(record);
  }
  return missing;
}

export interface Origin {
  url: string;
  api: FakeApi;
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
  const api: FakeApi = { writers: new Set(), store: new Map(), hits: [], force: null };
  const server: Server = createHttpServer((request, response) => {
    void (async () => {
      const path = decodeURIComponent(new URL(request.url ?? '/', 'http://x').pathname);
      const conditional = request.headers['if-none-match'] !== undefined;
      const authorization = request.headers.authorization;
      if (path.startsWith('/api/v1/')) {
        const chunks: Buffer[] = [];
        for await (const chunk of request) chunks.push(chunk as Buffer);
        const text = Buffer.concat(chunks).toString('utf8');
        const body = text ? (JSON.parse(text) as Rec) : null;
        const presented = authorization?.startsWith('Bearer ') ? authorization.slice(7) : '';
        const method = request.method ?? 'GET';
        api.hits.push({ method, path, ifMatch: request.headers['if-match'] as string | undefined, authorization, body });
        const reply = inactive.has(presented)
          ? { status: 403, body: { code: inactive.get(presented) }, headers: undefined }
          : !valid.has(presented)
            ? { status: 401, body: { code: 'unauthorized' }, headers: undefined }
            : handleApi(api, method, new URL(request.url ?? '/', 'http://x'), presented, body);
        const headers: Record<string, string> = { ...(reply.headers ?? {}) };
        if (reply.body !== undefined) headers['content-type'] = reply.status >= 400 ? 'application/problem+json' : 'application/json';
        response.writeHead(reply.status, headers).end(reply.body === undefined ? undefined : JSON.stringify(reply.body));
        return;
      }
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
    api,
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
    apiUrl: `${origin.url}/api/v1`,
    siteUrl: `${origin.url}/site`,
    cacheDir,
    offline: false,
    memoryLimit: '512MB',
    threads: 2,
    queryTimeoutMs: 30000,
    fetchTimeoutMs: 5000,
    token: TOKEN,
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
