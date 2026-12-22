import { getDb, query, queryObjects, esc, type QueryResult } from './duckdb';
import { SQL_ROW_LIMIT } from '../../app/config';

export const LOCAL_TABLE = 'fichier_local';

export interface ColumnInfo {
  name: string;
  type: string;
}

export interface TableInfo {
  name: string;
  rows: number | null;
  columns: ColumnInfo[];
}

export function stripSemicolon(sql: string): string {
  return sql.trim().replace(/;+\s*$/, '');
}

export function runLimited(sql: string, limit = SQL_ROW_LIMIT): Promise<QueryResult> {
  return query(stripSemicolon(sql), limit);
}

export interface ErrorPosition {
  line: number;
  column: number;
  offset: number;
  length: number;
}

export function errorPosition(message: string, sql: string): ErrorPosition | null {
  const lines = sql.split('\n');
  const match = /LINE (\d+): ([^\n]*)\n( *)\^/.exec(message);
  if (match) {
    const line = Number(match[1]);
    const prefix = `LINE ${line}: `;
    const column = Math.max(0, match[3]!.length - prefix.length);
    const text = lines[line - 1];
    if (text !== undefined) {
      const offset = lines.slice(0, line - 1).reduce((sum, l) => sum + l.length + 1, 0) + Math.min(column, text.length);
      const word = /^[\w."]+/.exec(text.slice(column));
      return { line, column: column + 1, offset, length: word ? word[0].length : 1 };
    }
  }
  const near = /at or near "([^"]+)"/.exec(message);
  if (near) {
    const index = sql.indexOf(near[1]!);
    if (index >= 0) {
      const before = sql.slice(0, index).split('\n');
      return { line: before.length, column: before[before.length - 1]!.length + 1, offset: index, length: near[1]!.length };
    }
  }
  return null;
}

export async function introspect(): Promise<TableInfo[]> {
  const columns = await queryObjects<{ table_name: string; column_name: string; data_type: string }>(
    `SELECT table_name, column_name, data_type FROM information_schema.columns WHERE table_schema = 'main' ORDER BY table_name, ordinal_position`,
  );
  const sizes = await queryObjects<{ table_name: string; estimated_size: number }>(
    `SELECT table_name, estimated_size::BIGINT AS estimated_size FROM duckdb_tables() WHERE schema_name = 'main'`,
  );
  const rows = new Map(sizes.map((s) => [s.table_name, Number(s.estimated_size)]));
  const tables = new Map<string, TableInfo>();
  for (const c of columns) {
    const table = tables.get(c.table_name) ?? { name: c.table_name, rows: rows.get(c.table_name) ?? null, columns: [] };
    table.columns.push({ name: c.column_name, type: c.data_type });
    tables.set(c.table_name, table);
  }
  return [...tables.values()];
}

export async function exportParquet(sql: string): Promise<Uint8Array> {
  const db = await getDb();
  const name = `export-${Date.now()}.parquet`;
  await query(`COPY (${stripSemicolon(sql)}) TO '${esc(name)}' (FORMAT PARQUET)`);
  try {
    return await db.copyFileToBuffer(name);
  } finally {
    await db.dropFile(name);
  }
}

export async function loadLocalCsv(file: File): Promise<number> {
  const db = await getDb();
  const name = `local-${Date.now()}.csv`;
  await db.registerFileBuffer(name, new Uint8Array(await file.arrayBuffer()));
  await query(`CREATE OR REPLACE TABLE ${LOCAL_TABLE} AS SELECT * FROM read_csv_auto('${esc(name)}', header = true)`);
  const count = await queryObjects<{ n: number }>(`SELECT count(*)::BIGINT AS n FROM ${LOCAL_TABLE}`);
  return Number(count[0]?.n ?? 0);
}

export interface CompletionItem {
  label: string;
  type: string;
  detail?: string;
  info?: string;
}

export interface CompletionNode {
  self: CompletionItem;
  children: CompletionItem[];
}

export function buildCompletionSchema(
  tables: TableInfo[],
  describe: (table: string, column: string) => string | undefined,
): Record<string, CompletionNode> {
  const schema: Record<string, CompletionNode> = {};
  for (const t of tables) {
    schema[t.name] = {
      self: { label: t.name, type: 'class', detail: t.rows === null ? 'table' : `${t.rows} lignes` },
      children: t.columns.map((c) => ({ label: c.name, type: 'property', detail: c.type, info: describe(t.name, c.name) })),
    };
  }
  return schema;
}
