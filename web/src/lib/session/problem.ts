import type { Problem } from './types';

const MESSAGES: Record<string, string> = {
  invalid_credentials: 'Pseudonyme ou mot de passe incorrect.',
  account_suspended: 'Compte suspendu. Contactez l’équipe pour en savoir plus.',
  mfa_invalid: 'Code incorrect.',
  mfa_locked: 'Trop de codes incorrects : réessayez dans 15 minutes.',
  recovery_invalid: 'Pseudonyme ou code incorrect.',
  recovery_locked: 'Trop d’essais : la récupération est bloquée pendant 1 heure.',
  grade_insufficient: 'Votre grade ne donne pas accès à cette fonction.',
  rate_limited: 'Trop de tentatives : patientez une minute avant de réessayer.',
  pseudonym_taken: 'Ce pseudonyme est déjà utilisé.',
  email_taken: 'Cette adresse e-mail est déjà utilisée par un autre compte.',
  registration_closed: 'Les inscriptions sont fermées pour le moment.',
  consent_version_mismatch: 'La politique ou les règles ont changé : rechargez la page.',
  refresh_invalid: 'Votre session a expiré : reconnectez-vous.',
  refresh_reused: 'Votre session a été fermée par sécurité : reconnectez-vous.',
  network: 'Connexion impossible au serveur.',
  validation: 'Certaines valeurs sont invalides.',
  photo_quota_exceeded: 'Quota de photos atteint : supprimez d’anciennes photos (la corbeille compte aussi) puis réessayez.',
  outside_territory: 'Hors du territoire suivi. Déplacez le repère à l’intérieur du territoire, ou demandez à un administrateur de l’étendre.',
  unavailable: 'Service momentanément indisponible.',
};

const STATUS_MESSAGES: Record<number, string> = {
  0: 'Connexion impossible au serveur.',
  401: 'Votre session a expiré : reconnectez-vous.',
  403: 'Vous n’avez pas les droits nécessaires pour cette action.',
  404: 'Introuvable : cet élément a peut-être été supprimé ou déplacé.',
  409: 'Conflit : l’élément a changé entre-temps. Rechargez puis recommencez.',
  412: 'Cet élément a été modifié par quelqu’un d’autre. Rechargez la page pour voir la dernière version.',
  413: 'Fichier trop volumineux.',
  422: 'Certaines valeurs sont invalides.',
  429: 'Trop de requêtes : patientez un instant avant de réessayer.',
  500: 'Erreur du serveur. Réessayez dans un instant.',
  502: 'Service momentanément indisponible. Réessayez dans un instant.',
  503: 'Service momentanément indisponible. Réessayez dans un instant.',
  504: 'Le serveur met trop de temps à répondre. Réessayez dans un instant.',
};

export function messageFor(status: number, code: string): string {
  return MESSAGES[code] ?? STATUS_MESSAGES[status] ?? (status >= 500 ? STATUS_MESSAGES[500]! : 'Une erreur est survenue.');
}

const FIELD_PATTERNS: [RegExp, (m: RegExpExecArray) => string][] = [
  [/^required$/i, () => 'Champ obligatoire.'],
  [/at most (\d+) characters?/i, (m) => `${m[1]} caractères au plus.`],
  [/at least (\d+) characters?/i, (m) => `${m[1]} caractères au moins.`],
  [/must not be in the future/i, () => 'La date ne peut pas être dans le futur.'],
  [/must be between (\S+) and (\S+)/i, (m) => `Valeur attendue entre ${m[1]} et ${m[2]}.`],
  [/not a valid date|invalid date/i, () => 'Date invalide.'],
  [/unknown (code|value)|not allowed|invalid/i, () => 'Valeur invalide.'],
];

export function fieldMessage(message: string): string {
  for (const [pattern, text] of FIELD_PATTERNS) {
    const m = pattern.exec(message);
    if (m) return text(m);
  }
  return /\b(the|must|at|is|are|be|not|too|of|and|than|should|cannot|expected|unknown|missing|failed)\b|^[a-z]+(_[a-z]+)+$/i.test(message) ? 'Valeur invalide.' : message;
}

export class ApiError extends Error {
  readonly status: number;
  readonly code: string;
  readonly problem: Problem | null;

  constructor(status: number, problem: Problem | null) {
    super(messageFor(status, problem?.code ?? (status === 0 ? 'network' : 'internal')));
    this.name = 'ApiError';
    this.status = status;
    this.code = problem?.code ?? (status === 0 ? 'network' : 'internal');
    this.problem = problem;
  }
}

export async function readProblem(response: Response): Promise<Problem | null> {
  try {
    const body = (await response.json()) as Partial<Problem>;
    if (typeof body?.code === 'string') return body as Problem;
  } catch {
    return null;
  }
  return null;
}

export function problemMessage(error: unknown): string {
  if (error instanceof ApiError) {
    if (error.code === 'account_rejected') {
      const reason = error.problem?.detail;
      return reason ? `Compte refusé : ${reason}` : 'Compte refusé.';
    }
    if (error.code === 'outside_territory') {
      return `${error.problem?.detail ?? 'Hors du territoire suivi'}. Déplacez le repère à l’intérieur du territoire, ou demandez à un administrateur de l’étendre.`;
    }
    return messageFor(error.status, error.code);
  }
  return 'Une erreur est survenue.';
}

export function isGradeRefusal(error: unknown): boolean {
  return error instanceof ApiError && error.status === 403 && error.code === 'grade_insufficient' && error.problem?.required_grade === 'confirmed_observer';
}
