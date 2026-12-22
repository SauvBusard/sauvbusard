import * as duckdb from '@duckdb/duckdb-wasm';
import ehWasm from '@duckdb/duckdb-wasm/dist/duckdb-eh.wasm?url';
import ehWorker from '@duckdb/duckdb-wasm/dist/duckdb-browser-eh.worker.js?url';
import mvpWasm from '@duckdb/duckdb-wasm/dist/duckdb-mvp.wasm?url';
import mvpWorker from '@duckdb/duckdb-wasm/dist/duckdb-browser-mvp.worker.js?url';
import { createTableSql, TABLES } from './schema';
import { SQL_ROW_LIMIT } from '../../app/config';
import type { Cell } from '../export/csv';

export interface QueryResult {
  columns: string[];
  rows: Cell[][];
  truncated: boolean;
}

let dbPromise: Promise<duckdb.AsyncDuckDB> | null = null;
let connPromise: Promise<duckdb.AsyncDuckDBConnection> | null = null;
let epoch = 0;

async function startDb(): Promise<duckdb.AsyncDuckDB> {
  const bundle = await duckdb.selectBundle({
    mvp: { mainModule: mvpWasm, mainWorker: mvpWorker },
    eh: { mainModule: ehWasm, mainWorker: ehWorker },
  });
  const worker = new Worker(bundle.mainWorker!);
  const db = new duckdb.AsyncDuckDB(new duckdb.VoidLogger(), worker);
  await db.instantiate(bundle.mainModule, bundle.pthreadWorker);
  return db;
}

export function getDb(): Promise<duckdb.AsyncDuckDB> {
  dbPromise ??= startDb();
  return dbPromise;
}

function getConn(): Promise<duckdb.AsyncDuckDBConnection> {
  connPromise ??= getDb().then((db) => db.connect());
  return connPromise;
}

export async function loadTables(fetchFile: (file: string) => Promise<ArrayBuffer>): Promise<void> {
  const mine = epoch;
  const db = await getDb();
  const conn = await getConn();
  const stale = () => {
    if (mine !== epoch) throw new Error('Chargement interrompu : la session a changé.');
  };
  await Promise.all(
    TABLES.map(async (table) => {
      const bytes = new Uint8Array(await fetchFile(table.file));
      stale();
      await db.registerFileBuffer(table.file, bytes);
    }),
  );
  try {
    for (const table of TABLES) {
      stale();
      await conn.query(createTableSql(table, table.file));
    }
  } finally {
    await Promise.all(TABLES.map((table) => db.dropFile(table.file).catch(() => undefined)));
  }
}

export async function resetDb(): Promise<void> {
  epoch++;
  const pending = dbPromise;
  dbPromise = null;
  connPromise = null;
  queue = Promise.resolve();
  if (!pending) return;
  try {
    const db = await pending;
    await db.terminate();
  } catch {
    return;
  }
}

type ArrowValue = unknown;

export function normalizeValue(value: ArrowValue, typeName: string): Cell {
  if (value === null || value === undefined) return null;
  if (typeof value === 'bigint') {
    const n = Number(value);
    return Number.isSafeInteger(n) ? n : value.toString();
  }
  if (typeof value === 'number') {
    if (/^Date|^Timestamp/.test(typeName)) {
      const iso = new Date(value).toISOString();
      return /^Date/.test(typeName) ? iso.slice(0, 10) : iso.replace('T', ' ').slice(0, 19);
    }
    return value;
  }
  if (typeof value === 'string' || typeof value === 'boolean') return value;
  if (value instanceof Date) return value.toISOString().slice(0, 10);
  if (/^Decimal/.test(typeName)) {
    const scale = Number(/e\+(\d+)/.exec(typeName)?.[1] ?? 0);
    const n = Number(String(value)) / 10 ** scale;
    return Number.isFinite(n) ? n : String(value);
  }
  return String(value);
}

interface RecordBatchLike {
  numRows: number;
  schema: { fields: { name: string; type: { toString(): string } }[] };
  getChildAt(i: number): { get(i: number): ArrowValue } | null;
}

export function batchToRows(batch: RecordBatchLike): { columns: string[]; rows: Cell[][] } {
  const fields = batch.schema.fields;
  const columns = fields.map((f) => f.name);
  const types = fields.map((f) => String(f.type));
  const vectors = fields.map((_, i) => batch.getChildAt(i));
  const rows: Cell[][] = [];
  for (let r = 0; r < batch.numRows; r++) {
    rows.push(vectors.map((v, c) => normalizeValue(v?.get(r), types[c]!)));
  }
  return { columns, rows };
}

let queue: Promise<unknown> = Promise.resolve();

function serialize<T>(task: () => Promise<T>): Promise<T> {
  const run = queue.then(task, task);
  queue = run.catch(() => undefined);
  return run;
}

export function query(sql: string, limit = Number.POSITIVE_INFINITY): Promise<QueryResult> {
  return serialize(() => runQuery(sql, limit));
}

async function runQuery(sql: string, limit: number): Promise<QueryResult> {
  const conn = await getConn();
  const reader = await conn.send(sql, true);
  let columns: string[] = [];
  const rows: Cell[][] = [];
  let truncated = false;
  try {
    for await (const batch of reader) {
      const part = batchToRows(batch as unknown as RecordBatchLike);
      columns = part.columns;
      for (const row of part.rows) {
        if (rows.length >= limit) {
          truncated = true;
          break;
        }
        rows.push(row);
      }
      if (truncated) break;
    }
  } finally {
    if (truncated) await conn.cancelSent();
  }
  return { columns, rows, truncated };
}

export async function cancelQuery(): Promise<void> {
  const conn = await getConn();
  await conn.cancelSent();
}

export function queryLimited(sql: string): Promise<QueryResult> {
  return query(sql, SQL_ROW_LIMIT);
}

export function esc(value: string): string {
  return value.replace(/'/g, "''");
}

export async function queryObjects<T extends Record<string, Cell>>(sql: string): Promise<T[]> {
  const { columns, rows } = await query(sql);
  return rows.map((row) => Object.fromEntries(columns.map((c, i) => [c, row[i] ?? null])) as T);
}

export function readableError(error: unknown): string {
  const raw = error instanceof Error ? error.message : String(error);
  try {
    const parsed = JSON.parse(raw) as { exception_message?: string };
    if (parsed.exception_message) return parsed.exception_message;
  } catch {
    return raw;
  }
  return raw;
}
