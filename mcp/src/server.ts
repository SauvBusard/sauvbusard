import { McpServer } from '@modelcontextprotocol/server';
import * as z from 'zod/v4';
import type { Config } from './config.js';
import { COORDINATE_ROUNDING, COORDINATE_TABLES, DEFAULT_MAX_ROWS, Engine, MAX_ROWS_LIMIT, QueryRefused, QueryTimeout } from './engine.js';
import { AuthError } from './http.js';
import { redact, registerSecret } from './secret.js';
import { TABLES } from './tables.js';
import { extractSection, listSections, loadGuide, loadSchemaDoc, pickExamples, type Guide, type SchemaDoc } from './knowledge.js';
import { cacheSize, CacheExpiredError, NoTokenError, purgeCache, readSyncedAt, syncSnapshot, type SnapshotState } from './snapshot.js';
import { VERSION } from './version.js';

const PRIVACY =
  "Ces données sont réservées aux membres inscrits et validés de la protection des busards, à des fins de conservation : ne les utilisez jamais pour localiser un nid, ré-identifier une personne (observateur, agriculteur, propriétaire) ni les republier ou les résumer publiquement. Les résultats des outils sont transmis au fournisseur d'IA choisi par l'utilisateur : n'en demandez pas plus que nécessaire et préférez les agrégats.";

const INSTRUCTIONS = `Serveur local d'analyse des données SauvBusard (protection des busards, LPO), accès réservé aux membres validés. Les requêtes s'exécutent en SQL DuckDB, en lecture seule, sur une copie locale.
Démarche : get_guide (conventions, vocabulaire) puis get_schema (colonnes réelles), éventuellement list_examples, puis explain_query pour valider et run_query pour exécuter. Les codes (espèce, statut, culture...) se décodent avec la table codes. Les coordonnées sont arrondies à 0,1 degré par défaut, pour ne pas envoyer de positions exactes de nids à un fournisseur d'IA tiers. ${PRIVACY}`;

const MCP_GUIDE_NOTE =
  "Note du serveur MCP : les sept tables sont déjà chargées (ne rejouez pas les CREATE TABLE ... read_csv du guide, les fichiers ne sont pas lisibles depuis le SQL) ; lat et lon de nests et observations sont arrondies à 0,1 degré ; manifest.json n'est pas lisible en SQL, utilisez snapshot_info pour la date et les effectifs.";

const columnsShape = z.array(z.object({ name: z.string(), type: z.string() }));

const text = (value: string, structured?: Record<string, unknown>) => ({
  content: [{ type: 'text' as const, text: redact(value) }],
  ...(structured ? { structuredContent: JSON.parse(redact(JSON.stringify(structured))) as Record<string, unknown> } : {}),
});
const fail = (message: string) => ({ isError: true as const, content: [{ type: 'text' as const, text: redact(message) }] });

const cell = (value: unknown): string => {
  if (value === null || value === undefined) return '';
  const raw = typeof value === 'object' ? JSON.stringify(value) : String(value);
  return raw.replace(/\|/g, '\\|').replace(/\r?\n/g, ' ');
};

export function markdownTable(columns: { name: string }[], rows: unknown[][]): string {
  const head = `| ${columns.map((c) => cell(c.name)).join(' | ')} |`;
  const rule = `| ${columns.map(() => '---').join(' | ')} |`;
  return [head, rule, ...rows.map((row) => `| ${row.map(cell).join(' | ')} |`)].join('\n');
}

type Loaded = { state: SnapshotState; engine: Engine };

const isAccessError = (error: unknown) => error instanceof AuthError || error instanceof NoTokenError || error instanceof CacheExpiredError;

export interface SchemaTable {
  name: string;
  description: string | null;
  rows: number | null;
  columns: { name: string; type: string; description: string | null }[];
}

export interface SchemaData {
  data_available: boolean;
  notice: string | null;
  snapshot_date: string | null;
  schema_version: number;
  access: string | null;
  coordinates: string;
  tables: SchemaTable[];
}

export class Runtime {
  private loading: Promise<Loaded> | null = null;
  private syntax: Promise<Engine> | null = null;
  private knowledge: { guide: Guide; schemaDoc: SchemaDoc | null } | null = null;

  constructor(readonly config: Config) {
    registerSecret(config.token);
  }

  ready(): Promise<Loaded> {
    if (!this.loading) {
      const attempt = this.load();
      this.loading = attempt;
      attempt.catch((error) => {
        if (!isAccessError(error) && this.loading === attempt) this.loading = null;
      });
    }
    return this.loading;
  }

  private async load(): Promise<Loaded> {
    const state = await syncSnapshot(this.config);
    return { state, engine: await Engine.create(state, this.config) };
  }

  async explainEngine(): Promise<Engine> {
    try {
      return (await this.ready()).engine;
    } catch {
      this.syntax ??= Engine.createEmpty(this.config);
      return this.syntax;
    }
  }

  private async current(): Promise<Loaded | null> {
    return this.loading ? this.loading.catch(() => null) : null;
  }

  async refresh() {
    const previous = await this.current();
    const before = previous?.state.manifest.generated_at ?? null;
    try {
      const state = await syncSnapshot(this.config);
      const engine = await Engine.create(state, this.config);
      previous?.engine.close();
      this.loading = Promise.resolve({ state, engine });
      this.knowledge = null;
      return { state, before };
    } catch (error) {
      if (isAccessError(error)) {
        previous?.engine.close();
        const denied = Promise.reject(error) as Promise<Loaded>;
        denied.catch(() => undefined);
        this.loading = denied;
      }
      throw error;
    }
  }

  async purge() {
    (await this.current())?.engine.close();
    this.loading = null;
    this.knowledge = null;
    return purgeCache(this.config.cacheDir);
  }

  async docs() {
    if (!this.knowledge) {
      const [guide, schema] = await Promise.all([loadGuide(this.config), loadSchemaDoc(this.config)]);
      this.knowledge = { guide, schemaDoc: schema.doc };
    }
    return this.knowledge;
  }

  async schema(): Promise<SchemaData> {
    const { schemaDoc } = await this.docs();
    const coordinates = this.config.allowCoordinates ? 'telles que publiées dans le snapshot' : COORDINATE_ROUNDING;
    const withDocs = (info: { name: string; rows: number | null; columns: { name: string; type: string }[] }): SchemaTable => {
      const doc = schemaDoc?.tables.get(info.name);
      return {
        name: info.name,
        description: doc?.description ?? null,
        rows: info.rows,
        columns: info.columns.map((column) => {
          const note = COORDINATE_TABLES.has(info.name) && (column.name === 'lat' || column.name === 'lon') && !this.config.allowCoordinates ? "Valeur arrondie à 0,1 degré (environ 10 km) par ce serveur." : null;
          const described = [doc?.columns.get(column.name), note].filter(Boolean).join(' ');
          return { ...column, description: described || null };
        }),
      };
    };
    try {
      const { state, engine } = await this.ready();
      const tables = (await engine.describeTables()).map(withDocs);
      return { data_available: true, notice: null, snapshot_date: state.manifest.generated_at, schema_version: state.manifest.schema_version, access: state.manifest.access ?? null, coordinates, tables };
    } catch (error) {
      const notice = `Données indisponibles, schéma documenté (sans effectifs) : ${error instanceof Error ? error.message : String(error)}`;
      const tables = TABLES.map((table) => withDocs({ name: table.name, rows: null, columns: table.columns.map(([name, type]) => ({ name, type })) }));
      return { data_available: false, notice, snapshot_date: null, schema_version: 1, access: null, coordinates, tables };
    }
  }

  close() {
    void this.current().then((loaded) => loaded?.engine.close());
    void this.syntax?.then((engine) => engine.close());
  }
}

export async function renderSchemaMarkdown(runtime: Runtime, only?: string): Promise<{ markdown: string; data: SchemaData }> {
  const data = await runtime.schema();
  const tables = only ? data.tables.filter((t) => t.name === only) : data.tables;
  const parts = [
    data.data_available
      ? `Snapshot du ${data.snapshot_date} (schema_version ${data.schema_version}, accès ${data.access ?? 'inconnu'}). Types DuckDB. Coordonnées lat/lon : ${data.coordinates}.`
      : `${data.notice}\nTypes DuckDB. Coordonnées lat/lon : ${data.coordinates}.`,
  ];
  for (const table of tables) {
    parts.push(`\n## ${table.name}${table.rows === null ? '' : ` (${table.rows} lignes)`}${table.description ? `\n${table.description}` : ''}`);
    parts.push(table.columns.map((c) => `- ${c.name} ${c.type}${c.description ? ` : ${c.description}` : ''}`).join('\n'));
  }
  return { markdown: parts.join('\n'), data: { ...data, tables } };
}

function queryFailure(error: unknown) {
  if (error instanceof QueryRefused || error instanceof QueryTimeout || isAccessError(error)) return fail((error as Error).message);
  const message = error instanceof Error ? error.message : String(error);
  return fail(`${message}\n\nIndice : appelez get_schema pour vérifier les noms de tables, de colonnes et leurs types.`);
}

export function createServer(config: Config): { server: McpServer; runtime: Runtime } {
  const runtime = new Runtime(config);
  const server = new McpServer({ name: 'sauvbusard', title: 'SauvBusard : données de suivi', version: VERSION }, { instructions: INSTRUCTIONS });
  const readOnly = (openWorld: boolean) => ({ readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: openWorld });

  server.registerTool(
    'get_guide',
    {
      title: 'Guide SQL SauvBusard',
      description:
        "Returns the SauvBusard SQL guide (conventions, vocabulary, table semantics, pitfalls) as markdown. Call it first. Fetched from the project site and cached, with an embedded fallback when the site is unreachable. Pass `section` (heading title or slug, partial match accepted) to get only one section; the response always lists the available sections. " + PRIVACY,
      inputSchema: z.object({ section: z.string().optional().describe('Heading title or slug of the section to return') }),
      outputSchema: z.object({ source: z.enum(['site', 'cache', 'bundled']), sections: z.array(z.object({ title: z.string(), level: z.number(), slug: z.string() })), warning: z.string().nullable() }),
      annotations: readOnly(true),
    },
    async ({ section }) => {
      const { guide } = await runtime.docs();
      const sections = listSections(guide.content);
      let content = guide.content;
      if (section) {
        const found = extractSection(guide.content, section);
        if (found === null) return fail(`Section « ${section} » introuvable. Sections disponibles : ${sections.map((s) => s.slug).join(', ')}`);
        content = found;
      }
      return text(`${MCP_GUIDE_NOTE}\n\n${content}`, { source: guide.source, sections, warning: guide.warning ?? null });
    },
  );

  server.registerTool(
    'get_schema',
    {
      title: 'Schéma des tables',
      description:
        'Returns the tables of the loaded snapshot with column names, DuckDB types, row counts and the snapshot date, computed from the actual local data (or, when no valid access token is configured, the documented schema without row counts, flagged by data_available=false) and enriched with descriptions from the site when available. lat/lon are rounded to 0.1 degree by default. Call it before writing SQL. Optional `table` restricts to one table.',
      inputSchema: z.object({ table: z.string().optional().describe('Table name, e.g. nests') }),
      outputSchema: z.object({
        data_available: z.boolean(),
        notice: z.string().nullable(),
        snapshot_date: z.string().nullable(),
        schema_version: z.number(),
        access: z.string().nullable(),
        coordinates: z.string(),
        tables: z.array(z.object({ name: z.string(), description: z.string().nullable(), rows: z.number().nullable(), columns: z.array(z.object({ name: z.string(), type: z.string(), description: z.string().nullable() })) })),
      }),
      annotations: readOnly(true),
    },
    async ({ table }) => {
      try {
        const names = TABLES.map((t) => t.name);
        if (table && !names.includes(table)) return fail(`Table « ${table} » inconnue. Tables : ${names.join(', ')}`);
        const { markdown, data } = await renderSchemaMarkdown(runtime, table);
        return text(markdown, { ...data });
      } catch (error) {
        return fail(error instanceof Error ? error.message : String(error));
      }
    },
  );

  const exampleList = async () => pickExamples((await runtime.docs()).schemaDoc);

  server.registerTool(
    'list_examples',
    {
      title: 'Exemples de requêtes',
      description: 'Lists worked example SQL queries (id, title, description) for the SauvBusard tables. Use get_example with an id to get the SQL.',
      inputSchema: z.object({}),
      outputSchema: z.object({ source: z.enum(['site', 'bundled']), examples: z.array(z.object({ id: z.string(), title: z.string(), description: z.string() })) }),
      annotations: readOnly(true),
    },
    async () => {
      const { source, examples } = await exampleList();
      const brief = examples.map(({ id, title, description }) => ({ id, title, description }));
      return text(brief.map((e) => `- ${e.id} : ${e.title}`).join('\n'), { source, examples: brief });
    },
  );

  server.registerTool(
    'get_example',
    {
      title: "Exemple de requête",
      description: 'Returns the SQL text of one example query by id (see list_examples). Run it with run_query, adapting years and filters.',
      inputSchema: z.object({ id: z.string().describe('Example id from list_examples') }),
      outputSchema: z.object({ id: z.string(), title: z.string(), description: z.string(), sql: z.string(), reading: z.string().optional() }),
      annotations: readOnly(true),
    },
    async ({ id }) => {
      const { examples } = await exampleList();
      const example = examples.find((e) => e.id === id);
      if (!example) return fail(`Exemple « ${id} » introuvable. Ids : ${examples.map((e) => e.id).join(', ')}`);
      const reading = example.reading ? `\n\nLecture : ${example.reading}` : '';
      const note = /manifest\.json|read_csv|read_json/.test(example.sql) ? '\n\nNote MCP : cette requête lit des fichiers, ce que ce serveur interdit ; utilisez snapshot_info ou les tables déjà chargées.' : '';
      return text(`${example.title}\n\n\`\`\`sql\n${example.sql}\n\`\`\`${reading}${note}`, { ...example });
    },
  );

  server.registerTool(
    'run_query',
    {
      title: 'Exécuter une requête SQL',
      description:
        `Runs ONE read-only DuckDB SQL statement (SELECT/WITH/FROM, DESCRIBE, SUMMARIZE, SHOW, EXPLAIN) on the local snapshot tables and returns columns, rows (JSON in structuredContent) and a markdown table. Writes, multiple statements, SET/PRAGMA changes, ATTACH, INSTALL/LOAD, COPY and any file or network access are refused by the engine. Results are capped at max_rows (default ${DEFAULT_MAX_ROWS}, max ${MAX_ROWS_LIMIT}) and the response says when truncated: aggregate in SQL rather than fetching raw rows. DuckDB errors are returned verbatim. ` + PRIVACY,
      inputSchema: z.object({
        sql: z.string().min(1).describe('One SQL statement'),
        max_rows: z.number().int().min(1).max(MAX_ROWS_LIMIT).optional().describe(`Row cap, default ${DEFAULT_MAX_ROWS}`),
        timeout_ms: z.number().int().min(100).max(120000).optional().describe(`Timeout in ms, default ${config.queryTimeoutMs}`),
      }),
      outputSchema: z.object({
        columns: columnsShape,
        rows: z.array(z.array(z.unknown())),
        row_count: z.number(),
        truncated: z.boolean(),
        truncation_reason: z.enum(['max_rows', 'output_size']).nullable(),
        elapsed_ms: z.number(),
        notes: z.array(z.string()),
      }),
      annotations: readOnly(false),
    },
    async ({ sql, max_rows, timeout_ms }) => {
      try {
        const { engine } = await runtime.ready();
        const result = await engine.query(sql, max_rows ?? DEFAULT_MAX_ROWS, timeout_ms ?? config.queryTimeoutMs);
        const notice = result.truncated
          ? `\n\nRésultat tronqué à ${result.rowCount} lignes (${result.truncationReason === 'max_rows' ? 'max_rows' : 'taille de la réponse'}) : agrégez, filtrez ou ajoutez LIMIT/OFFSET.`
          : `\n\n${result.rowCount} ligne(s) en ${result.elapsedMs} ms.`;
        const notes =
          !config.allowCoordinates && /\b(lat|lon)\b/i.test(sql)
            ? ["lat et lon sont arrondies à 0,1 degré (environ 10 km) par ce serveur : un regroupement par maille est plus grossier que dans la documentation et les effectifs par maille sont plus élevés ; ce choix évite d'envoyer des positions exactes de nids à un fournisseur d'IA tiers."]
            : [];
        return text(markdownTable(result.columns, result.rows) + notice + notes.map((n) => `\n\nNote : ${n}`).join(''), {
          columns: result.columns,
          rows: result.rows,
          row_count: result.rowCount,
          truncated: result.truncated,
          truncation_reason: result.truncationReason ?? null,
          elapsed_ms: result.elapsedMs,
          notes,
        });
      } catch (error) {
        return queryFailure(error);
      }
    },
  );

  server.registerTool(
    'explain_query',
    {
      title: "Valider et expliquer une requête",
      description:
        'Validates one read-only SQL statement without running it (works without an access token, against the documented empty schema) (parse, bind tables and columns, check it is a read) and returns its output columns with types and the DuckDB query plan. Use it to catch errors before run_query.',
      inputSchema: z.object({ sql: z.string().min(1).describe('One SQL statement, without EXPLAIN') }),
      outputSchema: z.object({ valid: z.boolean(), columns: columnsShape, plan: z.string() }),
      annotations: readOnly(false),
    },
    async ({ sql }) => {
      try {
        const engine = await runtime.explainEngine();
        const result = await engine.explain(sql, config.queryTimeoutMs);
        return text(`Requête valide.\n\nColonnes : ${result.columns.map((c) => `${c.name} ${c.type}`).join(', ')}\n\n${result.plan}`, { valid: true, columns: result.columns, plan: result.plan });
      } catch (error) {
        return queryFailure(error);
      }
    },
  );

  const info = async () => {
    const { state } = await runtime.ready();
    return {
      source_url: config.snapshotUrl,
      snapshot_date: state.manifest.generated_at,
      schema_version: state.manifest.schema_version,
      access: state.manifest.access ?? null,
      attribution: state.manifest.attribution,
      cache_path: state.dir,
      cache_bytes: await cacheSize(state.dir),
      synced_at: await readSyncedAt(state.dir),
      offline: config.offline,
      tables: [...state.tableFiles.keys()],
      warnings: state.warnings,
    };
  };
  const infoShape = z.object({
    source_url: z.string(),
    snapshot_date: z.string(),
    schema_version: z.number(),
    access: z.string().nullable(),
    attribution: z.string(),
    cache_path: z.string(),
    cache_bytes: z.number(),
    synced_at: z.string().nullable(),
    offline: z.boolean(),
    tables: z.array(z.string()),
    warnings: z.array(z.string()),
  });

  server.registerTool(
    'snapshot_info',
    {
      title: 'Informations sur le snapshot',
      description: 'Returns the snapshot date, source URL, local cache path and size, the loaded tables and the cache validation date. Requires a valid access token.',
      inputSchema: z.object({}),
      outputSchema: infoShape,
      annotations: readOnly(false),
    },
    async () => {
      try {
        const data = await info();
        return text(Object.entries(data).map(([key, value]) => `${key} : ${Array.isArray(value) ? value.join(', ') : value}`).join('\n'), data);
      } catch (error) {
        return fail(error instanceof Error ? error.message : String(error));
      }
    },
  );

  server.registerTool(
    'refresh_snapshot',
    {
      title: 'Actualiser le snapshot',
      description: 'Checks the source for a newer snapshot and re-downloads only the files whose checksum changed (integrity verified against the manifest SHA-256). Writes only to the local cache. Fails in offline mode.',
      inputSchema: z.object({}),
      outputSchema: infoShape.extend({ previous_snapshot_date: z.string().nullable(), downloaded: z.array(z.string()) }),
      annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: true, openWorldHint: true },
    },
    async () => {
      try {
        if (config.offline) return fail('Mode hors ligne : actualisation impossible.');
        const { state, before } = await runtime.refresh();
        const data = { ...(await info()), previous_snapshot_date: before, downloaded: state.downloaded };
        return text(
          `Snapshot du ${data.snapshot_date}${before === data.snapshot_date ? ' (inchangé)' : ` (précédent : ${before ?? 'aucun'})`}. Fichiers téléchargés : ${state.downloaded.join(', ') || 'aucun'}.`,
          data,
        );
      } catch (error) {
        return fail(error instanceof Error ? error.message : String(error));
      }
    },
  );

  server.registerTool(
    'purge_cache',
    {
      title: 'Purger le cache local',
      description: 'Deletes the locally cached data (snapshot files, cached guide) and unloads the engine. The next data query downloads again with the token. Use it when the data must not stay on this machine.',
      inputSchema: z.object({}),
      outputSchema: z.object({ removed: z.array(z.string()), bytes: z.number(), cache_dir: z.string() }),
      annotations: { readOnlyHint: false, destructiveHint: true, idempotentHint: true, openWorldHint: false },
    },
    async () => {
      const { removed, bytes } = await runtime.purge();
      return text(`Cache purgé (${removed.length} dossier(s), ${bytes} octets) dans ${config.cacheDir}.`, { removed, bytes, cache_dir: config.cacheDir });
    },
  );

  server.registerResource(
    'guide',
    'sauvbusard://guide',
    { title: 'Guide SQL SauvBusard', description: 'Guide de rédaction des requêtes SQL (markdown)', mimeType: 'text/markdown' },
    async (uri) => ({ contents: [{ uri: uri.href, mimeType: 'text/markdown', text: (await runtime.docs()).guide.content }] }),
  );

  server.registerResource(
    'schema',
    'sauvbusard://schema',
    { title: 'Schéma du snapshot', description: 'Tables, colonnes, types, effectifs (JSON)', mimeType: 'application/json' },
    async (uri) => ({ contents: [{ uri: uri.href, mimeType: 'application/json', text: JSON.stringify((await runtime.schema()), null, 2) }] }),
  );

  server.registerPrompt(
    'ecrire_requete_sql',
    {
      title: 'Écrire une requête SQL SauvBusard',
      description: 'Guide pas à pas pour répondre à une question sur les données SauvBusard avec une requête SQL vérifiée.',
      argsSchema: z.object({ question: z.string().describe('Question à laquelle répondre avec les données') }),
    },
    ({ question }) => ({
      messages: [
        {
          role: 'user' as const,
          content: {
            type: 'text' as const,
            text: `Réponds à cette question avec les données SauvBusard : ${question}\n\n1. Appelle get_guide puis get_schema (et list_examples si utile).\n2. Écris une seule requête DuckDB en lecture seule ; agrège en SQL.\n3. Valide avec explain_query, exécute avec run_query, corrige selon l'erreur.\n4. Réponds en français : la requête SQL finale, les résultats, la date du snapshot et les limites (effectifs faibles, données floutées).\n${PRIVACY}`,
          },
        },
      ],
    }),
  );

  return { server, runtime };
}
