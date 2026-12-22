import { createHash } from 'node:crypto';
import { readdir, readFile, rm, stat, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { TOKEN_HOWTO, type Config } from './config.js';
import { AuthError, downloadVerified, ensureDir, fetchTextCached, sha256File } from './http.js';
import { log } from './log.js';
import { TABLES } from './tables.js';

export interface ManifestFile {
  name: string;
  media_type: string;
  rows: number;
  bytes: number;
  sha256: string;
}

export interface Manifest {
  generated_at: string;
  schema_version: number;
  licence: string;
  attribution: string;
  blur_grid_m: number;
  files: ManifestFile[];
}

export interface SnapshotState {
  dir: string;
  manifest: Manifest;
  tableFiles: Map<string, string>;
  origin: 'network' | 'revalidated' | 'cache';
  downloaded: string[];
  warnings: string[];
}

const SAFE_NAME = /^[a-z_]+\.(csv|parquet)$/;

export function snapshotDir(config: Config): string {
  const key = createHash('sha256').update(config.snapshotUrl).digest('hex').slice(0, 10);
  return join(config.cacheDir, `snapshot-${key}`);
}

export function parseManifest(text: string): Manifest {
  const raw = JSON.parse(text) as Partial<Manifest>;
  if (typeof raw.generated_at !== 'string' || !Array.isArray(raw.files) || raw.schema_version !== 1) {
    throw new Error('manifest.json invalide ou schema_version non pris en charge (attendu : 1)');
  }
  return raw as Manifest;
}

function pickFiles(manifest: Manifest): Map<string, ManifestFile> {
  const byName = new Map(manifest.files.map((file) => [file.name, file]));
  const picked = new Map<string, ManifestFile>();
  for (const table of TABLES) {
    const file = byName.get(`${table.file}.parquet`) ?? byName.get(`${table.file}.csv`);
    if (file && SAFE_NAME.test(file.name)) picked.set(table.name, file);
  }
  return picked;
}

async function localMatches(path: string, file: ManifestFile): Promise<boolean> {
  try {
    const info = await stat(path);
    return info.size === file.bytes && (await sha256File(path)) === file.sha256.toLowerCase();
  } catch {
    return false;
  }
}

export class NoTokenError extends Error {
  constructor() {
    super(`Aucun jeton d'accès configuré : les données ne sont pas disponibles. ${TOKEN_HOWTO}`);
  }
}

export class CacheExpiredError extends Error {}

const now = (config: Config) => (config.now ?? Date.now)();

export async function readSyncedAt(dir: string): Promise<string | null> {
  try {
    return (JSON.parse(await readFile(join(dir, 'state.json'), 'utf8')) as { synced_at: string }).synced_at;
  } catch {
    return null;
  }
}

async function assertCacheFresh(config: Config, dir: string, reason: string): Promise<void> {
  const syncedAt = await readSyncedAt(dir);
  const age = syncedAt ? now(config) - Date.parse(syncedAt) : Infinity;
  if (age > config.maxCacheAgeMs) {
    throw new CacheExpiredError(
      `Cache des données trop ancien (limite ${Math.round(config.maxCacheAgeMs / 86_400_000)} jours depuis la dernière validation avec un jeton) et ${reason}. Relancez en ligne avec un jeton valide.`,
    );
  }
}

export async function purgeCache(cacheDir: string): Promise<{ removed: string[]; bytes: number }> {
  const removed: string[] = [];
  let bytes = 0;
  let entries: string[] = [];
  try {
    entries = await readdir(cacheDir);
  } catch {
    return { removed, bytes };
  }
  for (const entry of entries) {
    if (!/^(snapshot|site)-[0-9a-f]{10}$/.test(entry)) continue;
    const dir = join(cacheDir, entry);
    bytes += await cacheSize(dir).catch(() => 0);
    await rm(dir, { recursive: true, force: true });
    removed.push(entry);
  }
  return { removed, bytes };
}

export async function syncSnapshot(config: Config): Promise<SnapshotState> {
  if (!config.token) throw new NoTokenError();
  const dir = snapshotDir(config);
  await ensureDir(config.cacheDir);
  await ensureDir(dir);
  const manifestPath = join(dir, 'manifest.json');
  const warnings: string[] = [];
  let result;
  try {
    result = await fetchTextCached({
      url: new URL('manifest.json', config.snapshotUrl).href,
      file: manifestPath,
      offline: config.offline,
      timeoutMs: config.fetchTimeoutMs,
      token: config.token,
    });
  } catch (error) {
    if (error instanceof AuthError) await rm(dir, { recursive: true, force: true });
    throw error;
  }
  if (result.text === null) {
    throw new Error(
      config.offline
        ? `Mode hors ligne : aucun snapshot en cache dans ${dir}. Lancez une fois sans --offline.`
        : `Snapshot indisponible (${result.warning ?? 'erreur inconnue'}) et aucun cache dans ${dir}.`,
    );
  }
  if (result.origin === 'cache') {
    await assertCacheFresh(config, dir, config.offline ? 'le mode hors ligne empêche la revalidation' : 'le serveur est injoignable');
  }
  if (result.warning) warnings.push(result.warning);
  const manifest = parseManifest(result.text);
  const picked = pickFiles(manifest);
  const tableFiles = new Map<string, string>();
  const downloaded: string[] = [];
  for (const [table, file] of picked) {
    const path = join(dir, file.name);
    if (!(await localMatches(path, file))) {
      if (config.offline) {
        warnings.push(`${file.name} absent ou altéré dans le cache (mode hors ligne) : table ${table} indisponible`);
        continue;
      }
      try {
        await downloadVerified({
          url: new URL(file.name, config.snapshotUrl).href,
          dest: path,
          sha256: file.sha256,
          bytes: file.bytes,
          timeoutMs: Math.max(config.fetchTimeoutMs, 120000),
          token: config.token,
        });
        downloaded.push(file.name);
      } catch (error) {
        if (error instanceof AuthError) {
          await rm(dir, { recursive: true, force: true });
          throw error;
        }
        warnings.push(`${file.name} : ${error instanceof Error ? error.message : String(error)}`);
        continue;
      }
    }
    tableFiles.set(table, path);
  }
  if (tableFiles.size === 0) throw new Error(`Aucune table exploitable dans le snapshot. ${warnings.join(' ')}`);
  if (result.origin !== 'cache') {
    await writeFile(join(dir, 'state.json'), JSON.stringify({ synced_at: new Date(now(config)).toISOString(), downloaded }, null, 2), { mode: 0o600 });
  }
  for (const warning of warnings) log(warning);
  return { dir, manifest, tableFiles, origin: result.origin === 'network' ? 'network' : result.origin === 'revalidated' ? 'revalidated' : 'cache', downloaded, warnings };
}

export async function cacheSize(dir: string): Promise<number> {
  let total = 0;
  for (const entry of await readdir(dir, { withFileTypes: true })) {
    if (entry.isFile()) total += (await stat(join(dir, entry.name))).size;
  }
  return total;
}
