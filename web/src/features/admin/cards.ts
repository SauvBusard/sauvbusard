import { formatDate } from '../../lib/ui/format';
import { reasonLabel } from '../auth/cardLogic';
import { EVENT_LABEL, EVENT_SHORT, TARGET_LABEL, type AdminEvent, type AdminMembershipCard, type AdminUser } from './api';

export const APPROVE_BLOCKED = 'Impossible de valider : la carte d’adhérent n’a pas été envoyée.';

export type CardFilter = 'all' | 'to_verify' | 'missing' | 'requested';

export function approvalBlocked(user: Pick<AdminUser, 'status' | 'membership_card'>, required: boolean): boolean {
  if (!required) return false;
  if (user.status !== 'pending' && user.status !== 'rejected') return false;
  return user.membership_card.state === 'missing' || user.membership_card.state === 'requested';
}

const FILTER_STATE: Record<CardFilter, string | null> = { all: null, to_verify: 'submitted', missing: 'missing', requested: 'requested' };

export function cardFilterState(filter: CardFilter): string | null {
  return FILTER_STATE[filter];
}

export interface CardActions {
  view: boolean;
  approve: { shown: boolean; blocked: boolean };
  verify: boolean;
  request: boolean;
  reject: boolean;
}

export function cardActions(user: Pick<AdminUser, 'status' | 'membership_card'>, required: boolean, self = false): CardActions {
  const pending = user.status === 'pending';
  const active = user.status === 'active';
  return {
    view: user.membership_card.file_stored,
    approve: { shown: pending, blocked: approvalBlocked(user, required) },
    verify: !self && active && user.membership_card.state === 'submitted',
    request: !self && (pending || active),
    reject: pending,
  };
}

export function requestTooltip(card: AdminMembershipCard): string {
  return `${reasonLabel(card.resubmit_reason)}${card.requested_at ? ` (demandée le ${formatDate(card.requested_at)})` : ''}`;
}

export function adminCardLine(card: AdminMembershipCard): string {
  const verifier = card.verified_by_pseudonym ?? 'un administrateur supprimé';
  switch (card.state) {
    case 'verified':
      return `Carte vérifiée le ${formatDate(card.verified_at)} par ${verifier}`;
    case 'submitted':
      return `Carte reçue le ${formatDate(card.submitted_at)}, à vérifier${card.verified_at ? ` (précédente carte vérifiée le ${formatDate(card.verified_at)} par ${verifier})` : ''}`;
    case 'requested':
      return `Nouvelle carte demandée le ${formatDate(card.requested_at)} : ${reasonLabel(card.resubmit_reason)}`;
    case 'missing':
      return 'Carte d’adhérent manquante';
    case 'not_required':
      return 'Carte d’adhérent non requise (compte antérieur ou créé par un administrateur)';
  }
}

export const CARD_FILTER_OPTIONS = [
  { value: '', label: 'Toutes' },
  { value: 'submitted', label: 'À vérifier' },
  { value: 'verified', label: 'Vérifiée' },
  { value: 'missing', label: 'Manquante' },
  { value: 'requested', label: 'Demandée' },
  { value: 'not_required', label: 'Non requise' },
];

export function cardsHomeLink(): string {
  return '/admin/utilisateurs?statut=active&carte=submitted';
}

const REASON_SHORT: Record<string, string> = { unreadable: 'carte illisible', invalid: 'carte non valide', expired: 'carte expirée' };

export function eventSuffix(action: string, detail: Record<string, unknown>): string {
  if (action !== 'membership_card_requested' || typeof detail.reason !== 'string') return '';
  const short = REASON_SHORT[detail.reason];
  return short ? ` (${short})` : '';
}

const CONTENT = new Set(['observation', 'nest', 'nest_visit', 'nest_chick', 'photo', 'video']);
export const CARD_ACTIONS = new Set(['membership_card_viewed', 'membership_card_verified', 'membership_card_requested']);

export function eventText(e: Pick<AdminEvent, 'action' | 'target_type' | 'target_id' | 'detail'>): string {
  const id8 = e.target_id.slice(-8);
  const named = typeof e.detail.pseudonym === 'string' ? e.detail.pseudonym : typeof e.detail.name === 'string' ? e.detail.name : null;
  const subject = named ?? (CONTENT.has(e.target_type) ? `${(TARGET_LABEL[e.target_type] ?? '').toLowerCase()} ${id8}` : id8);
  return `${EVENT_LABEL[e.action] ?? e.action} ${subject}${eventSuffix(e.action, e.detail)}`;
}

export interface EventParts {
  lead: string;
  subject: string | null;
  href: string | null;
  trail: string;
}

const SUBJECT_FALLBACK: Record<string, string> = {
  user: 'ce compte',
  observation: 'cette observation',
  nest: 'ce nid',
  nest_visit: 'cette visite de nid',
  nest_chick: 'ce poussin',
  photo: 'cette photo',
  video: 'cette vidéo',
  field_day: 'cette journée de terrain',
  sector: 'ce secteur',
};

const NOUN_IN_LABEL = /(le compte|le secteur|le territoire suivi)$/;

function subjectHref(type: string, id: string): string | null {
  if (type === 'user') return `/admin/utilisateurs/${id}`;
  if (type === 'observation') return `/observations/${id}`;
  if (type === 'nest') return `/nids/${id}`;
  return null;
}

export function eventParts(e: Pick<AdminEvent, 'action' | 'target_type' | 'target_id' | 'detail'>, names: Record<string, string> = {}): EventParts {
  const lead = EVENT_LABEL[e.action] ?? e.action;
  const trail = eventSuffix(e.action, e.detail);
  const named = typeof e.detail.pseudonym === 'string' ? e.detail.pseudonym : typeof e.detail.name === 'string' ? e.detail.name : (names[e.target_id] ?? null);
  const href = subjectHref(e.target_type, e.target_id);
  if (named) return { lead, subject: named, href, trail };
  if (NOUN_IN_LABEL.test(lead)) return { lead, subject: null, href: null, trail };
  return { lead, subject: SUBJECT_FALLBACK[e.target_type] ?? 'cet élément', href, trail };
}

export function newestFirst<T extends { at: string }>(events: T[]): T[] {
  return [...events].sort((a, b) => Date.parse(b.at) - Date.parse(a.at));
}

export function journalAction(e: Pick<AdminEvent, 'action' | 'target_type' | 'target_id' | 'detail'>): string {
  return CARD_ACTIONS.has(e.action) ? eventText(e) : (EVENT_SHORT[e.action] ?? e.action);
}
