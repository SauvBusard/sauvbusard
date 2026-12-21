import type { Problem } from './types';

export class ApiError extends Error {
  readonly status: number;
  readonly code: string;
  readonly problem: Problem | null;

  constructor(status: number, problem: Problem | null) {
    super(problem?.detail ?? problem?.title ?? `HTTP ${status}`);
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

const MESSAGES: Record<string, string> = {
  invalid_credentials: 'Pseudonyme ou mot de passe incorrect.',
  account_suspended: 'Compte suspendu. Contactez l’équipe pour en savoir plus.',
  mfa_invalid: 'Code incorrect.',
  mfa_locked: 'Trop de codes incorrects : réessayez dans 15 minutes.',
  recovery_invalid: 'Pseudonyme ou code incorrect.',
  recovery_locked: 'Trop d’essais : la récupération est bloquée pendant 1 heure.',
  rate_limited: 'Trop de tentatives : patientez une minute avant de réessayer.',
  pseudonym_taken: 'Ce pseudonyme est déjà utilisé.',
  registration_closed: 'Les inscriptions sont fermées pour le moment.',
  consent_version_mismatch: 'La politique ou les règles ont changé : rechargez la page.',
  refresh_invalid: 'Votre session a expiré : reconnectez-vous.',
  refresh_reused: 'Votre session a été fermée par sécurité : reconnectez-vous.',
  network: 'Connexion impossible au serveur.',
  validation: 'Certaines valeurs sont invalides.',
  unavailable: 'Service momentanément indisponible.',
};

export function problemMessage(error: unknown): string {
  if (error instanceof ApiError) {
    if (error.code === 'account_rejected') {
      const reason = error.problem?.detail;
      return reason ? `Compte refusé : ${reason}` : 'Compte refusé.';
    }
    return MESSAGES[error.code] ?? error.problem?.detail ?? 'Une erreur est survenue.';
  }
  return 'Une erreur est survenue.';
}
