const MONTH = new Intl.DateTimeFormat('fr-FR', { month: 'long', year: 'numeric', timeZone: 'UTC' });

export function memberSince(value: string): string {
  if (!/^\d{4}-\d{2}$/.test(value)) return '–';
  return MONTH.format(new Date(`${value}-01T00:00:00Z`));
}

export const ROLE_LABELS: Record<string, string> = {
  observer: 'Observateur',
  confirmed_observer: 'Observateur confirmé',
  data_manager: 'Manageur de données',
  admin: 'Administrateur',
};

export const LEVEL_LABELS: Record<string, string> = {
  new: 'Nouveau',
  bronze: 'Bronze',
  silver: 'Argent',
  gold: 'Or',
};

export interface PublicUser {
  id: string;
  pseudonym: string;
  display_name: string | null;
  role: string;
  member_since: string;
  observation_count: number;
  nest_count: number;
  votes_up_received: number;
  votes_down_received: number;
  endorsement_count: number;
  reputation: number;
  reputation_level: string;
  endorsed_by_me: boolean;
  blocked_by_me: boolean;
}

export function toggleEndorsement(user: PublicUser): PublicUser {
  const next = !user.endorsed_by_me;
  return { ...user, endorsed_by_me: next, endorsement_count: Math.max(0, user.endorsement_count + (next ? 1 : -1)) };
}
