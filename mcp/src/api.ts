import { assertSafeUrl } from './http.js';
import { VERSION } from './version.js';

export const WRITE_HOWTO =
  "Pour modifier vos données avec l'assistant, créez sur le site (Compte > Sécurité > Jetons d'accès) un nouveau jeton en cochant « Autoriser la modification de mes données (MCP) », puis remplacez la valeur de SAUVBUSARD_TOKEN et redémarrez le client. Les jetons en lecture seule restent valables pour l'analyse.";

export class ApiFailure extends Error {
  constructor(
    readonly status: number,
    readonly code: string,
    message: string,
    readonly current?: Record<string, unknown>,
  ) {
    super(message);
  }
}

export interface ApiReply<T> {
  status: number;
  etag: string | null;
  body: T;
}

interface Problem {
  code?: string;
  detail?: string;
  errors?: { field?: string; message?: string }[];
  server_record?: Record<string, unknown>;
}

function explain(status: number, problem: Problem, retryAfter: string | null): string {
  const code = problem.code ?? '';
  if (status === 401) return "Jeton refusé par le serveur : invalide, expiré ou révoqué. Créez-en un nouveau sur le site (Compte > Sécurité > Jetons d'accès) et mettez à jour SAUVBUSARD_TOKEN.";
  if (status === 403) {
    if (code === 'token_scope_insufficient') return `Ce jeton est en lecture seule : aucune modification n'a été faite. ${WRITE_HOWTO}`;
    if (code === 'personal_token_not_allowed') return "Action refusée aux jetons personnels : le compte, la sécurité, les jetons, l'administration des comptes et l'effacement définitif se gèrent uniquement sur le site ou dans l'application.";
    if (code === 'mfa_enrolment_required') return "Cette action demande une session administrateur ouverte avec la double authentification : faites-la sur le site. Un jeton personnel garde seulement les droits ordinaires (vos données, celles de votre secteur si vous êtes coordinateur).";
    if (problem.detail === 'terms_required') return "Acceptez d'abord les règles de la communauté dans l'application ou sur le site, puis réessayez.";
    if (code === 'account_pending') return "Compte en attente de validation : un administrateur doit approuver votre inscription.";
    if (code === 'account_deletion_pending') return 'Suppression du compte en cours : les modifications sont coupées.';
    return `Vous n'avez pas le droit de modifier cet élément (mêmes droits que dans l'application : vos propres données, ou celles de votre secteur si vous en êtes coordinateur)${code && code !== 'forbidden' ? ` [${code}]` : ''}.`;
  }
  if (status === 404) return "Élément introuvable : identifiant inconnu, déjà dans la corbeille ou invisible pour vous.";
  if (status === 409 || status === 412) {
    if (code === 'stale') return "L'élément a été modifié entre-temps (la version fournie ne correspond plus) : rien n'a été écrit. Relisez-le avec get_observation ou get_nest, montrez les nouvelles valeurs à l'utilisateur, puis recommencez avec le nouvel etag.";
    return `Conflit signalé par le serveur (${code || status}).`;
  }
  if (status === 422) {
    if (code === 'invalid_transition') return `Changement de statut refusé (${problem.detail ?? code}), rien n'a été écrit : un observateur suit l'ordre du cycle du nid ; un coordinateur du secteur peut corriger librement.`;
    const errors = (problem.errors ?? []).map((e) => `${e.field ?? '?'} : ${e.message ?? 'invalide'}`).join(' ; ');
    return `Données refusées par le serveur, rien n'a été écrit${errors ? ` : ${errors}` : ''}.`;
  }
  if (status === 429) return `Trop de modifications en peu de temps avec ce jeton${retryAfter ? ` : réessayez dans ${retryAfter} s` : ''}.`;
  return `Erreur du serveur (HTTP ${status}${code ? `, ${code}` : ''}).`;
}

export class Api {
  constructor(
    private readonly baseUrl: string,
    private readonly token: string | null,
    private readonly timeoutMs: number,
  ) {}

  async send<T = Record<string, unknown>>(method: string, path: string, options: { body?: unknown; ifMatch?: string } = {}): Promise<ApiReply<T>> {
    if (!this.token) throw new ApiFailure(0, 'no_token', "Aucun jeton configuré : définissez SAUVBUSARD_TOKEN avec un jeton personnel créé sur le site. " + WRITE_HOWTO);
    const url = `${this.baseUrl}${path}`;
    assertSafeUrl(url);
    const headers: Record<string, string> = { 'user-agent': `sauvbusard-mcp/${VERSION}`, accept: 'application/json', authorization: `Bearer ${this.token}` };
    if (options.body !== undefined) headers['content-type'] = 'application/json';
    if (options.ifMatch) headers['if-match'] = options.ifMatch;
    const response = await fetch(url, {
      method,
      headers,
      body: options.body === undefined ? undefined : JSON.stringify(options.body),
      signal: AbortSignal.timeout(this.timeoutMs),
      redirect: 'error',
    });
    const raw = await response.text();
    let parsed: unknown = null;
    try {
      parsed = raw ? JSON.parse(raw) : null;
    } catch {
      parsed = null;
    }
    if (!response.ok) {
      const problem = (parsed ?? {}) as Problem;
      throw new ApiFailure(response.status, problem.code ?? '', explain(response.status, problem, response.headers.get('retry-after')), problem.server_record);
    }
    return { status: response.status, etag: response.headers.get('etag'), body: parsed as T };
  }
}

export function defaultApiUrl(snapshotUrl: string): string {
  return new URL('../api/v1', snapshotUrl).href;
}
