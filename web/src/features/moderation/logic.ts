export type ReportTargetType = 'observation' | 'nest' | 'photo' | 'video' | 'user';
export type ReportReason = 'inappropriate' | 'harassment' | 'personal_data' | 'false_data' | 'spam' | 'other';
export type ReportStatus = 'open' | 'dismissed' | 'actioned';
export type Decision = 'dismiss' | 'trash' | 'suspend' | 'trash_and_suspend';

export const COMMENT_MAX = 500;
export const NOTE_MAX = 280;
export const LATE_HOURS = 24;
export const AUTO_HIDE_COUNT = 3;

export const REASONS: { code: ReportReason; label: string }[] = [
  { code: 'inappropriate', label: 'Contenu choquant' },
  { code: 'harassment', label: 'Harcèlement' },
  { code: 'personal_data', label: 'Données personnelles' },
  { code: 'false_data', label: 'Données fausses' },
  { code: 'spam', label: 'Indésirable' },
  { code: 'other', label: 'Autre' },
];

export const REASON_LABEL: Record<string, string> = Object.fromEntries(REASONS.map((r) => [r.code, r.label]));

export const TARGET_LABEL: Record<ReportTargetType, string> = {
  observation: 'Observation',
  nest: 'Nid',
  photo: 'Photo',
  video: 'Vidéo',
  user: 'Profil',
};

export function targetText(group: Pick<ReportGroup, 'target_type' | 'target_label'>): string {
  return group.target_label.trim() || TARGET_LABEL[group.target_type];
}

const TARGET_DEFINITE: Record<ReportTargetType, string> = {
  observation: 'L’observation',
  nest: 'Le nid',
  photo: 'La photo',
  video: 'La vidéo',
  user: 'Le profil',
};

export const STATUS_LABEL: Record<ReportStatus, string> = {
  open: 'Ouvert',
  dismissed: 'Sans suite',
  actioned: 'Mesure prise',
};

export interface ReportItem {
  id: string;
  reporter_id: string | null;
  reporter_pseudonym: string | null;
  reason: ReportReason;
  comment: string | null;
  created_at: string;
}

export interface ReportGroup {
  target_type: ReportTargetType;
  target_id: string;
  target_author_id: string | null;
  target_author_pseudonym: string | null;
  target_label: string;
  target_url_thumb: string | null;
  under_review: boolean;
  status: ReportStatus;
  open_count: number;
  first_reported_at: string;
  decision: Decision | null;
  resolved_at: string | null;
  reports: ReportItem[];
}

export const groupKey = (g: Pick<ReportGroup, 'target_type' | 'target_id'>) => `${g.target_type}:${g.target_id}`;

export function ageHours(since: string, now: number = Date.now()): number {
  return Math.max(0, Math.floor((now - Date.parse(since)) / 3_600_000));
}

export function ageLabel(hours: number): string {
  if (hours < 1) return '< 1 h';
  if (hours < 48) return `${hours} h`;
  return `${Math.floor(hours / 24)} j`;
}

export const isLate = (hours: number) => hours > LATE_HOURS;

export interface GroupFilter {
  reason: string;
  type: string;
}

export function filterGroups(groups: ReportGroup[], filter: GroupFilter): ReportGroup[] {
  return groups.filter((g) => (!filter.type || g.target_type === filter.type) && (!filter.reason || g.reports.some((r) => r.reason === filter.reason)));
}

export const reportCount = (g: ReportGroup) => (g.status === 'open' ? g.open_count : g.reports.length);

export function reasonSummary(group: ReportGroup): string {
  const counts = new Map<ReportReason, number>();
  for (const r of group.reports) counts.set(r.reason, (counts.get(r.reason) ?? 0) + 1);
  const ranked = [...counts.entries()].sort((a, b) => b[1] - a[1]);
  if (!ranked.length) return '';
  const first = REASON_LABEL[ranked[0]![0]] ?? ranked[0]![0];
  return ranked.length > 1 ? `${first} +${ranked.length - 1}` : first;
}

export function dominantReason(group: ReportGroup): ReportReason {
  const counts = new Map<ReportReason, number>();
  for (const r of group.reports) counts.set(r.reason, (counts.get(r.reason) ?? 0) + 1);
  let best: ReportReason = 'inappropriate';
  let top = 0;
  for (const [reason, n] of counts) {
    if (n > top) {
      best = reason;
      top = n;
    }
  }
  return best;
}

export interface Availability {
  dismiss: boolean;
  trash: boolean;
  suspend: boolean;
  trash_and_suspend: boolean;
}

export function availability(group: ReportGroup): Availability {
  const open = group.status === 'open';
  const canTrash = open && group.target_type !== 'user';
  const canSuspend = open && group.target_author_id !== null;
  return { dismiss: open, trash: canTrash, suspend: canSuspend, trash_and_suspend: canTrash && canSuspend };
}

export function effectText(decision: Decision, group: ReportGroup, reason: string): string {
  const what = TARGET_DEFINITE[group.target_type];
  const who = group.target_author_pseudonym ?? 'L’auteur';
  const why = (REASON_LABEL[reason] ?? reason).toLowerCase();
  const warned = `${who} verra le motif « ${why} » dans son journal de sécurité.`;
  switch (decision) {
    case 'dismiss':
      return `Les signalements seront clos sans suite. ${what} redevient visible s’il avait été mis en retrait automatiquement.`;
    case 'trash':
      return `${what} passera en corbeille, restaurable par un administrateur seulement. ${warned}`;
    case 'suspend':
      return group.target_type === 'user'
        ? `${who} sera suspendu et ne pourra plus se connecter. ${warned}`
        : `${who} sera suspendu et ne pourra plus se connecter ; ${what.toLowerCase()} reste en place. ${warned}`;
    case 'trash_and_suspend':
      return `${what} passera en corbeille et ${who} sera suspendu. ${warned}`;
  }
}

export function decisionTitle(decision: Decision): string {
  return { dismiss: 'Classer sans suite', trash: 'Mettre en corbeille', suspend: 'Suspendre l’auteur', trash_and_suspend: 'Corbeille et suspension' }[decision];
}

export function decisionRecap(decision: Decision): string {
  return { dismiss: 'Classé sans suite', trash: 'Mis en corbeille', suspend: 'Auteur suspendu', trash_and_suspend: 'Mis en corbeille et auteur suspendu' }[decision];
}

export function doneMessage(decision: Decision, group: ReportGroup): string {
  const what = TARGET_DEFINITE[group.target_type];
  switch (decision) {
    case 'dismiss':
      return 'Signalements classés sans suite.';
    case 'trash':
      return `${what} est en corbeille (restaurable depuis la corbeille d’administration).`;
    case 'suspend':
      return `${group.target_author_pseudonym ?? 'L’auteur'} est suspendu.`;
    case 'trash_and_suspend':
      return `${what} est en corbeille et ${group.target_author_pseudonym ?? 'l’auteur'} est suspendu.`;
  }
}

export type TriageAction = 'next' | 'previous' | 'dismiss' | 'trash' | 'suspend' | 'trash_and_suspend';

const KEYS: Record<string, TriageAction> = {
  j: 'next',
  ArrowDown: 'next',
  k: 'previous',
  ArrowUp: 'previous',
  d: 'dismiss',
  t: 'trash',
  s: 'suspend',
  b: 'trash_and_suspend',
};

export interface KeyLike {
  key: string;
  ctrlKey: boolean;
  metaKey: boolean;
  altKey: boolean;
  shiftKey: boolean;
}

export function triageAction(event: KeyLike): TriageAction | null {
  if (event.ctrlKey || event.metaKey || event.altKey || event.shiftKey) return null;
  return KEYS[event.key] ?? null;
}

export function validateComment(reason: string, comment: string): string | null {
  if (reason === 'other' && comment.trim() === '') return 'Précisez le motif';
  return null;
}

export function clampComment(value: string): string {
  return value.length > COMMENT_MAX ? value.slice(0, COMMENT_MAX) : value;
}

export interface ReportBody {
  id: string;
  target_type: ReportTargetType;
  target_id: string;
  reason: ReportReason;
  comment: string | null;
}

export function reportBody(id: string, target: { type: ReportTargetType; id: string }, reason: ReportReason, comment: string): ReportBody {
  const trimmed = comment.trim();
  return { id, target_type: target.type, target_id: target.id, reason, comment: trimmed === '' ? null : trimmed };
}

export function reportErrorMessage(status: number, code: string): string {
  if (status === 429) return 'Vous avez atteint la limite de 20 signalements par jour. Réessayez demain.';
  if (status === 404) return 'Ce contenu n’est plus disponible.';
  if (status === 422) return 'Vous ne pouvez pas signaler votre propre contenu.';
  if (status === 403) return 'Seuls les comptes actifs peuvent signaler un contenu.';
  if (code === 'network' || status === 0) return 'Connexion impossible au serveur. Réessayez.';
  return 'Le signalement n’a pas pu être envoyé. Réessayez.';
}
