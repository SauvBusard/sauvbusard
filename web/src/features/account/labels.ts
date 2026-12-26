import { gradeLabel } from '../../lib/session/grades';

export type SecurityEventKind =
  | 'registered'
  | 'approved'
  | 'rejected'
  | 'suspended'
  | 'reactivated'
  | 'password_changed'
  | 'password_recovered'
  | 'password_reset_by_admin'
  | 'reset_code_issued'
  | 'recovery_codes_regenerated'
  | 'mfa_enabled'
  | 'mfa_disabled'
  | 'mfa_reset_by_admin'
  | 'role_changed'
  | 'deletion_requested'
  | 'deletion_cancelled'
  | 'content_moderated'
  | 'token_created'
  | 'token_revoked'
  | 'push_device_registered'
  | 'push_device_removed'
  | 'token_write'
  | 'registration_resubmitted';

export type ReportReason = 'inappropriate' | 'harassment' | 'personal_data' | 'false_data' | 'spam' | 'other';

export interface SecurityEvent {
  kind: SecurityEventKind;
  at: string;
  by_admin: boolean;
  reason?: ReportReason | null;
  target_type?: string | null;
  target_id?: string | null;
  token_name?: string | null;
  token_action?: 'create' | 'update' | 'trash' | 'restore' | 'status' | null;
  role?: string | null;
}

export const EVENT_LABELS: Record<SecurityEventKind, string> = {
  registered: 'Compte créé',
  approved: 'Compte validé',
  rejected: 'Compte refusé',
  suspended: 'Compte suspendu',
  reactivated: 'Compte réactivé',
  password_changed: 'Mot de passe modifié',
  password_recovered: 'Mot de passe récupéré avec un code',
  password_reset_by_admin: 'Mot de passe réinitialisé par un administrateur',
  reset_code_issued: 'Code de réinitialisation émis',
  recovery_codes_regenerated: 'Codes de secours régénérés',
  mfa_enabled: 'Double authentification activée',
  mfa_disabled: 'Double authentification désactivée',
  mfa_reset_by_admin: 'Double authentification réinitialisée par un administrateur',
  role_changed: 'Rôle modifié',
  deletion_requested: 'Suppression du compte demandée',
  deletion_cancelled: 'Suppression du compte annulée',
  content_moderated: 'Contenu modéré',
  token_created: 'Jeton d’accès créé',
  token_revoked: 'Jeton d’accès révoqué',
  push_device_registered: 'Appareil de notification ajouté',
  push_device_removed: 'Appareil de notification retiré',
  token_write: 'Modification via jeton personnel',
  registration_resubmitted: 'Demande d’inscription renvoyée',
};

const TOKEN_ACTIONS: Record<string, string> = {
  create: 'création',
  update: 'modification',
  trash: 'mise à la corbeille',
  restore: 'restauration',
  status: 'changement de statut',
};

export const REASON_LABELS: Record<ReportReason, string> = {
  inappropriate: 'Contenu choquant',
  harassment: 'Harcèlement',
  personal_data: 'Données personnelles',
  false_data: 'Données fausses',
  spam: 'Indésirable',
  other: 'Autre',
};

export const TARGET_LABELS: Record<string, string> = {
  observation: 'Observation',
  nest: 'Nid',
  nest_visit: 'Visite de nid',
  nest_chick: 'Poussin',
  photo: 'Photo',
  video: 'Vidéo',
  user: 'Utilisateur',
};

export const REPORT_STATUS_LABELS: Record<string, { label: string; tone: 'neutral' | 'info' | 'success' }> = {
  open: { label: 'En cours d’examen', tone: 'info' },
  dismissed: { label: 'Sans suite', tone: 'neutral' },
  actioned: { label: 'Traité', tone: 'success' },
};

export function eventLabel(event: SecurityEvent): string {
  const base = EVENT_LABELS[event.kind] ?? event.kind;
  if (event.kind === 'token_write') {
    const what = [event.token_action ? TOKEN_ACTIONS[event.token_action] ?? event.token_action : null, event.target_type ? (TARGET_LABELS[event.target_type] ?? event.target_type).toLowerCase() : null].filter(Boolean).join(' : ');
    return `${base} « ${event.token_name ?? '?'} »${what ? ` (${what})` : ''}`;
  }
  if (event.reason) return `${base} (${REASON_LABELS[event.reason] ?? event.reason})`;
  if (event.role && (event.kind === 'role_changed' || event.kind === 'approved')) return `${base} : ${gradeLabel(event.role)}`;
  return base;
}

export function newEventCount(events: SecurityEvent[], seenAt: string | null): number {
  if (!seenAt) return 0;
  return events.filter((e) => e.at > seenAt).length;
}

export const VIEW_KIND_LABELS: Record<string, string> = {
  map: 'Carte',
  observations: 'Observations',
  nests: 'Nids',
  media: 'Photothèque',
  analysis: 'Analyse',
  sql: 'Atelier SQL',
  admin_users: 'Administration : utilisateurs',
  admin_trash: 'Administration : corbeille',
  admin_events: 'Administration : journal',
};

const VIEW_PATHS: Record<string, string> = {
  map: '/carte',
  observations: '/observations',
  nests: '/nids',
  media: '/medias',
  analysis: '/analyse',
  sql: '/sql',
  admin_users: '/admin/utilisateurs',
  admin_trash: '/admin/corbeille',
  admin_events: '/admin/journal',
};

export function viewHref(kind: string, state: string): string | null {
  const path = VIEW_PATHS[kind];
  if (!path) return null;
  if (kind === 'sql' || !state) return path;
  return `${path}?${state.replace(/^\?/, '')}`;
}
