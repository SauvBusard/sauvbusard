import { formatDate } from '../../lib/ui/format';
import { reasonLabel } from '../auth/cardLogic';
import type { AdminMembershipCard, AdminUser } from './api';

export const APPROVE_BLOCKED = 'Impossible de valider : la carte d’adhérent n’a pas été envoyée.';

export type CardFilter = 'all' | 'to_verify' | 'missing';

export function approvalBlocked(user: Pick<AdminUser, 'status' | 'membership_card'>, required: boolean): boolean {
  if (!required) return false;
  if (user.status !== 'pending' && user.status !== 'rejected') return false;
  return user.membership_card.state === 'missing' || user.membership_card.state === 'requested';
}

export function matchesCardFilter(user: Pick<AdminUser, 'membership_card'>, filter: CardFilter): boolean {
  const state = user.membership_card.state;
  if (filter === 'to_verify') return state === 'submitted';
  if (filter === 'missing') return state === 'missing' || state === 'requested';
  return true;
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
