import { DuckDBConnection, DuckDBInstance, StatementType } from '@duckdb/node-api';
import type { Config } from './config.js';
import type { SnapshotState } from './snapshot.js';
import { TABLES } from './tables.js';

export const DEFAULT_MAX_ROWS = 200;
export const MAX_ROWS_LIMIT = 5000;
const MAX_OUTPUT_CHARS = 600_000;

export class QueryRefused extends Error {}
export class QueryTimeout extends Error {}

export interface QueryResult {
  columns: { name: string; type: string }[];
  rows: unknown[][];
  rowCount: number;
  truncated: boolean;
  truncationReason?: 'max_rows' | 'output_size';
  elapsedMs: number;
}

export interface ExplainResult {
  columns: { name: string; type: string }[];
  plan: string;
}

export interface TableInfo {
  name: string;
  rows: number;
  columns: { name: string; type: string }[];
}

const STATEMENT_NAMES = Object.fromEntries(Object.entries(StatementType).filter(([, v]) => typeof v === 'number').map(([k, v]) => [v, k])) as Record<number, string>;
const ALLOWED = new Set<number>([StatementType.SELECT, StatementType.EXPLAIN]);

const quote = (value: string) => value.replace(/'/g, "''");

export const COORDINATE_TABLES = new Set(['nests', 'observations']);
export const COORDINATE_ROUNDING = 'arrondies à 0,1 degré (environ 10 km)';

function loadSql(name: string, path: string, allowCoordinates: boolean): string {
  const projection = COORDINATE_TABLES.has(name) && !allowCoordinates ? '* REPLACE (round(lat, 1) AS lat, round(lon, 1) AS lon)' : '*';
  if (path.endsWith('.parquet')) return `CREATE TABLE ${name} AS SELECT ${projection} FROM read_parquet('${quote(path)}')`;
  const table = TABLES.find((t) => t.name === name)!;
  const columns = table.columns.map(([column, type]) => `'${column}': '${type}'`).join(', ');
  return `CREATE TABLE ${name} AS SELECT ${projection} FROM read_csv('${quote(path)}', header = true, columns = {${columns}}, dateformat = '%Y-%m-%d')`;
}

function emptySql(name: string): string {
  const table = TABLES.find((t) => t.name === name)!;
  return `CREATE TABLE ${name} (${table.columns.map(([column, type]) => `${column} ${type}`).join(', ')})`;
}

async function lockDown(connection: DuckDBConnection): Promise<void> {
  await connection.run('SET enable_external_access = false');
  await connection.run('SET lock_configuration = true');
}

function newInstance(config: Config) {
  return DuckDBInstance.create(':memory:', {
    threads: String(config.threads),
    memory_limit: config.memoryLimit,
    autoinstall_known_extensions: 'false',
    autoload_known_extensions: 'false',
    allow_community_extensions: 'false',
    allow_unsigned_extensions: 'false',
  });
}

export class Engine {
  private tail: Promise<unknown> = Promise.resolve();

  private constructor(
    private readonly instance: DuckDBInstance,
    private readonly connection: DuckDBConnection,
    private readonly tables: string[],
  ) {}

  static async create(state: SnapshotState, config: Config): Promise<Engine> {
    const instance = await newInstance(config);
    const connection = await instance.connect();
    const tables: string[] = [];
    for (const [name, path] of state.tableFiles) {
      await connection.run(loadSql(name, path, config.allowCoordinates));
      tables.push(name);
    }
    await lockDown(connection);
    return new Engine(instance, connection, tables);
  }

  static async createEmpty(config: Config): Promise<Engine> {
    const instance = await newInstance(config);
    const connection = await instance.connect();
    for (const table of TABLES) await connection.run(emptySql(table.name));
    await lockDown(connection);
    return new Engine(instance, connection, TABLES.map((t) => t.name));
  }

  close(): void {
    this.connection.closeSync();
    this.instance.closeSync();
  }

  private serial<T>(work: () => Promise<T>): Promise<T> {
    const next = this.tail.then(work, work);
    this.tail = next.catch(() => undefined);
    return next;
  }

  private async prepareReadOnly(sql: string) {
    const statement = await this.connection.prepare(sql);
    const pivot = statement.statementType === StatementType.MULTI && (await this.connection.extractStatements(sql)).count === 1;
    if (!ALLOWED.has(statement.statementType) && !pivot) {
      const kind = STATEMENT_NAMES[statement.statementType] ?? String(statement.statementType);
      statement.destroySync();
      throw new QueryRefused(
        `Instruction refusée (${kind}) : seules les requêtes de lecture sont autorisées (SELECT, WITH, FROM, DESCRIBE, SUMMARIZE, SHOW, EXPLAIN), une seule instruction à la fois.`,
      );
    }
    return statement;
  }

  query(sql: string, maxRows: number, timeoutMs: number): Promise<QueryResult> {
    return this.serial(async () => {
      const started = performance.now();
      const statement = await this.prepareReadOnly(sql);
      let timedOut = false;
      await this.connection.run('BEGIN');
      const timer = setTimeout(() => {
        timedOut = true;
        this.connection.interrupt();
      }, timeoutMs);
      try {
        const reader = await statement.streamAndReadUntil(maxRows + 1);
        const columns = reader.columnNames().map((name, index) => ({ name, type: reader.columnType(index).toString() }));
        const wide = columns.map((column) => /^U?(BIG|HUGE)INT$/.test(column.type));
        const all = (reader.getRowsJson() as unknown[][]).map((row) =>
          row.map((value, index) => (wide[index] && typeof value === 'string' && Number.isSafeInteger(Number(value)) ? Number(value) : value)),
        );
        const rows: unknown[][] = [];
        let size = 0;
        let reason: QueryResult['truncationReason'];
        for (const row of all) {
          if (rows.length >= maxRows) {
            reason = 'max_rows';
            break;
          }
          size += JSON.stringify(row).length;
          if (size > MAX_OUTPUT_CHARS && rows.length > 0) {
            reason = 'output_size';
            break;
          }
          rows.push(row);
        }
        return { columns, rows, rowCount: rows.length, truncated: reason !== undefined, truncationReason: reason, elapsedMs: Math.round(performance.now() - started) };
      } catch (error) {
        if (timedOut) throw new QueryTimeout(`Requête interrompue après ${timeoutMs} ms. Réduisez les données (filtres, agrégations) ou augmentez timeout_ms.`);
        throw error;
      } finally {
        clearTimeout(timer);
        statement.destroySync();
        await this.connection.run('ROLLBACK').catch(() => undefined);
      }
    });
  }

  explain(sql: string, timeoutMs: number): Promise<ExplainResult> {
    return this.serial(async () => {
      const statement = await this.prepareReadOnly(sql);
      const columns = Array.from({ length: statement.columnCount }, (_, index) => ({
        name: statement.columnName(index),
        type: statement.columnType(index).toString(),
      }));
      const isExplain = statement.statementType === StatementType.EXPLAIN;
      statement.destroySync();
      if (isExplain) throw new QueryRefused("Fournissez la requête elle-même, sans EXPLAIN : l'outil l'ajoute.");
      const plan = await this.prepareReadOnly(`EXPLAIN ${sql}`);
      await this.connection.run('BEGIN');
      const timer = setTimeout(() => this.connection.interrupt(), timeoutMs);
      try {
        const reader = await plan.streamAndReadAll();
        return { columns, plan: reader.getRows().map((row) => String(row[row.length - 1])).join('\n') };
      } finally {
        clearTimeout(timer);
        plan.destroySync();
        await this.connection.run('ROLLBACK').catch(() => undefined);
      }
    });
  }

  describeTables(): Promise<TableInfo[]> {
    return this.serial(async () => {
      const infos: TableInfo[] = [];
      for (const name of this.tables) {
        const describe = await this.connection.runAndReadAll(`DESCRIBE ${name}`);
        const count = await this.connection.runAndReadAll(`SELECT count(*) FROM ${name}`);
        infos.push({
          name,
          rows: Number(count.getRows()[0]![0]),
          columns: describe.getRows().map((row) => ({ name: String(row[0]), type: String(row[1]) })),
        });
      }
      return infos;
    });
  }
}
