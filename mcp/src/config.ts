import { readFileSync, statSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { parseArgs } from 'node:util';
import { defaultApiUrl } from './api.js';
import { TOKEN_FORMAT } from './secret.js';

export const DEFAULT_SNAPSHOT_URL = 'https://api-bird.bb-bbb.com/snapshot/';
export const DEFAULT_SITE_URL = 'https://bird.bb-bbb.com';
export const TOKEN_HOWTO = "Créez un jeton d'accès personnel sur le site (Compte > Sécurité > Jetons d'accès), en cochant « Autoriser la modification de mes données (MCP) » seulement si l'assistant doit pouvoir modifier vos données ; l'accès aux données est réservé aux membres inscrits et validés par un administrateur, de grade manageur de données ou plus. Transmettez-le au serveur par la variable d'environnement SAUVBUSARD_TOKEN (ou --token-file <fichier>).";

export interface Config {
  snapshotUrl: string;
  apiUrl: string;
  siteUrl: string;
  cacheDir: string;
  offline: boolean;
  memoryLimit: string;
  threads: number;
  queryTimeoutMs: number;
  fetchTimeoutMs: number;
  token: string | null;
  maxCacheAgeMs: number;
  purge: boolean;
  now?: () => number;
}

export function defaultCacheDir(env: NodeJS.ProcessEnv = process.env, platform = process.platform): string {
  if (platform === 'win32') return join(env.LOCALAPPDATA ?? join(homedir(), 'AppData', 'Local'), 'sauvbusard-mcp', 'Cache');
  if (platform === 'darwin') return join(homedir(), 'Library', 'Caches', 'sauvbusard-mcp');
  return join(env.XDG_CACHE_HOME || join(homedir(), '.cache'), 'sauvbusard-mcp');
}

const withSlash = (url: string) => (url.endsWith('/') ? url : `${url}/`);
const noSlash = (url: string) => url.replace(/\/+$/, '');
const truthy = (value: string | undefined) => value !== undefined && /^(1|true|yes|on)$/i.test(value);
const DAY_MS = 86_400_000;

export const HELP = `sauvbusard-mcp : serveur MCP local (stdio) pour interroger en SQL DuckDB les données SauvBusard
et, avec un jeton autorisé à modifier, gérer ses observations et ses nids.
Accès réservé aux membres inscrits et validés : un jeton d'accès personnel est requis pour les données.

Jeton :
  SAUVBUSARD_TOKEN=sbp_...   variable d'environnement (jamais en argument de ligne de commande)
  --token-file <fichier>     lit le jeton dans un fichier

Options (ou variables d'environnement) :
  --snapshot-url <url>        SAUVBUSARD_SNAPSHOT_URL   base du snapshot (défaut ${DEFAULT_SNAPSHOT_URL})
  --api-url <url>             SAUVBUSARD_API_URL        API des lectures en direct et des modifications (défaut : déduite du snapshot, /api/v1)
  --site-url <url>            SAUVBUSARD_SITE_URL       site publiant le guide (défaut ${DEFAULT_SITE_URL})
  --cache-dir <dir>           SAUVBUSARD_CACHE_DIR      dossier de cache (défaut : dossier de cache de l'OS)
  --offline                   SAUVBUSARD_OFFLINE=1      n'utilise que le cache, aucun accès réseau
  --max-cache-age-days <n>    SAUVBUSARD_MAX_CACHE_AGE_DAYS  âge maximal du cache sans revalidation (défaut 7)
  --memory-limit <size>       SAUVBUSARD_MEMORY_LIMIT   limite mémoire DuckDB (défaut 1GB)
  --timeout-ms <ms>           SAUVBUSARD_TIMEOUT_MS     délai maximal d'une requête SQL (défaut 30000)
  --purge                     supprime les données en cache puis quitte
  -h, --help / -v, --version
`;

function readToken(env: NodeJS.ProcessEnv, tokenFile: string | undefined): string | null {
  let raw: string | undefined;
  if (tokenFile) {
    const mode = statSync(tokenFile).mode;
    if (process.platform !== 'win32' && (mode & 0o077) !== 0) {
      process.stderr.write(`[sauvbusard-mcp] attention : ${tokenFile} est lisible par d'autres utilisateurs (chmod 600 recommandé)\n`);
    }
    raw = readFileSync(tokenFile, 'utf8');
  } else {
    raw = env.SAUVBUSARD_TOKEN;
  }
  const token = raw?.trim();
  if (!token) return null;
  if (!TOKEN_FORMAT.test(token)) throw new Error("Format de jeton invalide : attendu « sbp_ » suivi de 43 caractères base64url. " + TOKEN_HOWTO);
  return token;
}

export function parseConfig(argv: string[], env: NodeJS.ProcessEnv = process.env): { config: Config; help: boolean; version: boolean } {
  const { values } = parseArgs({
    args: argv,
    options: {
      'snapshot-url': { type: 'string' },
      'api-url': { type: 'string' },
      'site-url': { type: 'string' },
      'cache-dir': { type: 'string' },
      'memory-limit': { type: 'string' },
      'timeout-ms': { type: 'string' },
      'token-file': { type: 'string' },
      'max-cache-age-days': { type: 'string' },
      offline: { type: 'boolean' },
      'allow-coordinates': { type: 'boolean' },
      purge: { type: 'boolean' },
      help: { type: 'boolean', short: 'h' },
      version: { type: 'boolean', short: 'v' },
    },
    strict: true,
  });
  const timeout = Number(values['timeout-ms'] ?? env.SAUVBUSARD_TIMEOUT_MS ?? 30000);
  const ageDays = Number(values['max-cache-age-days'] ?? env.SAUVBUSARD_MAX_CACHE_AGE_DAYS ?? 7);
  const onlyInfo = values.help || values.version;
  const snapshotUrl = withSlash(values['snapshot-url'] ?? env.SAUVBUSARD_SNAPSHOT_URL ?? DEFAULT_SNAPSHOT_URL);
  const config: Config = {
    snapshotUrl,
    apiUrl: noSlash(values['api-url'] ?? env.SAUVBUSARD_API_URL ?? defaultApiUrl(snapshotUrl)),
    siteUrl: noSlash(values['site-url'] ?? env.SAUVBUSARD_SITE_URL ?? DEFAULT_SITE_URL),
    cacheDir: values['cache-dir'] ?? env.SAUVBUSARD_CACHE_DIR ?? defaultCacheDir(env),
    offline: values.offline ?? truthy(env.SAUVBUSARD_OFFLINE),
    memoryLimit: values['memory-limit'] ?? env.SAUVBUSARD_MEMORY_LIMIT ?? '1GB',
    threads: Number(env.SAUVBUSARD_THREADS ?? 2),
    queryTimeoutMs: Number.isFinite(timeout) && timeout > 0 ? timeout : 30000,
    fetchTimeoutMs: 20000,
    token: onlyInfo || values.purge ? null : readToken(env, values['token-file']),
    maxCacheAgeMs: (Number.isFinite(ageDays) && ageDays > 0 ? ageDays : 7) * DAY_MS,
    purge: values.purge ?? false,
  };
  return { config, help: values.help ?? false, version: values.version ?? false };
}
