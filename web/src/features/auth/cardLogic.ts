import { formatDate } from '../../lib/ui/format';
import type { MembershipCard, MembershipCardReason, MembershipCardState } from '../../lib/session/types';
import type { MembershipCardPolicy } from '../../app/reference.svelte';
import type { PhotoOptions } from '../../lib/media/encoder';

export const REASON_LABEL: Record<MembershipCardReason, string> = {
  unreadable: 'Carte illisible (floue, coupée ou avec un reflet)',
  invalid: 'Carte non valide (autre association ou autre document)',
  expired: 'Carte expirée : envoyez la carte de l’année en cours',
};

export const REASON_CODES: MembershipCardReason[] = ['unreadable', 'invalid', 'expired'];

export const CARD_ACCEPT = 'image/jpeg,image/png,image/webp,image/heic,image/heif';

export const CARD_TEXT = {
  group: 'Votre adhésion à la LPO',
  label: 'Carte d’adhérent LPO',
  help: 'Pour vérifier votre adhésion, joignez une photo de votre carte d’adhérent LPO en cours de validité (ou une capture de votre carte numérique). Seuls les administrateurs de l’association la voient. Elle est conservée tant que votre compte existe et effacée avec lui.',
  helpSecondary: 'Seuls votre nom, votre numéro d’adhérent et la date de validité sont utiles : vous pouvez cacher le reste.',
  dropzone: 'Déposez l’image de votre carte ici',
  choose: 'Choisir une image…',
  preparing: 'Préparation de l’image…',
  ready: 'Carte prête à l’envoi',
  edit: 'Retoucher',
  change: 'Changer',
  tooSmall: 'Image trop petite : photographiez la carte de plus près.',
  unreadable: 'Impossible de lire cette image. Essayez une photo JPEG ou PNG, ou une autre image.',
  unsupportedFormat: 'Impossible de lire cette image : ce navigateur ne gère pas ce format (HEIC, AVIF…). Exportez la photo en JPEG ou PNG, ou prenez la carte en photo avec l’appareil photo.',
  empty: 'Le fichier est vide. Choisissez une autre image.',
  notImage: 'Ce fichier n’est pas une image (PDF, document…). Choisissez une photo ou une capture d’écran de votre carte.',
  disabledSubmit: 'Ajoutez votre carte d’adhérent et cochez les deux engagements pour continuer',
  leave: 'L’envoi de votre carte n’est pas terminé.',
  sent: 'Carte d’adhérent envoyée.',
  failedAfterRegistration: 'Votre carte n’a pas pu être envoyée. Vous pourrez la renvoyer depuis l’écran suivant.',
  retry: 'Réessayer',
  send: 'Envoyer',
  replaceConfirm: 'Votre nouvelle carte sera vérifiée par un administrateur. L’ancienne sera effacée. Votre compte reste actif.',
} as const;

export function sendingText(percent: number): string {
  return `Envoi de votre carte d’adhérent… ${Math.round(percent)} %`;
}

export function cardOptions(policy: Pick<MembershipCardPolicy, 'max_bytes' | 'max_long_side' | 'min_short_side'>): Partial<PhotoOptions> {
  return { maxLongSide: policy.max_long_side, minShortSide: policy.min_short_side, maxBytes: policy.max_bytes };
}

export function reasonLabel(code: string | null | undefined): string {
  return (code && REASON_LABEL[code as MembershipCardReason]) || '';
}

export function cardOf(me: { membership_card?: MembershipCard } | null | undefined): MembershipCard {
  return me?.membership_card ?? { state: 'not_required', submitted_at: null, resubmit_reason: null, requested_at: null, verified_at: null };
}

export interface PendingBlock {
  text: string;
  button: string | null;
}

export function pendingBlock(card: MembershipCard): PendingBlock | null {
  switch (card.state) {
    case 'not_required':
      return null;
    case 'missing':
      return { text: 'Il reste à envoyer votre carte d’adhérent LPO : un administrateur ne peut pas valider votre compte sans elle.', button: 'Envoyer ma carte' };
    case 'requested':
      return { text: `Un administrateur demande une nouvelle carte d’adhérent : ${reasonLabel(card.resubmit_reason)}.`, button: 'Envoyer une nouvelle carte' };
    case 'submitted':
      return { text: `Carte d’adhérent envoyée le ${formatDate(card.submitted_at)}. Un administrateur va la vérifier.`, button: 'Remplacer la carte' };
    case 'verified':
      return { text: 'Carte d’adhérent vérifiée.', button: 'Remplacer la carte' };
  }
}

export interface AccountBlock {
  text: string;
  canView: boolean;
  replace: string | null;
}

export function accountBlock(card: MembershipCard): AccountBlock {
  const canView = card.submitted_at !== null && card.state !== 'not_required' && card.state !== 'missing';
  switch (card.state) {
    case 'not_required':
      return { text: 'Aucune carte requise pour votre compte', canView: false, replace: null };
    case 'missing':
      return { text: 'Aucune carte envoyée', canView: false, replace: 'Envoyer une carte' };
    case 'submitted':
      return { text: `Envoyée le ${formatDate(card.submitted_at)}, en attente de vérification`, canView, replace: 'Remplacer la carte' };
    case 'verified':
      return { text: `Vérifiée le ${formatDate(card.verified_at)}`, canView, replace: 'Remplacer la carte' };
    case 'requested':
      return { text: `Nouvelle carte demandée : ${reasonLabel(card.resubmit_reason)}`, canView, replace: 'Envoyer une nouvelle carte' };
  }
}

export function bannerText(card: MembershipCard): string {
  return `Un administrateur demande une nouvelle carte d’adhérent : ${reasonLabel(card.resubmit_reason)}.`;
}

export function showBanner(me: { status: string; membership_card?: MembershipCard } | null | undefined, dismissed: boolean): boolean {
  return !!me && me.status === 'active' && cardOf(me).state === 'requested' && !dismissed;
}

export interface CardBadge {
  label: string;
  tone: 'neutral' | 'info' | 'success' | 'warning' | 'danger';
}

export const CARD_BADGE: Record<MembershipCardState, CardBadge> = {
  submitted: { label: 'Carte à vérifier', tone: 'info' },
  verified: { label: 'Carte vérifiée', tone: 'success' },
  missing: { label: 'Carte manquante', tone: 'warning' },
  requested: { label: 'Nouvelle carte demandée', tone: 'warning' },
  not_required: { label: 'Non requise', tone: 'neutral' },
};

export type SenderState =
  | { phase: 'idle' }
  | { phase: 'uploading'; percent: number }
  | { phase: 'done' }
  | { phase: 'failed'; message: string };

export type SenderEvent =
  | { type: 'start' }
  | { type: 'progress'; fraction: number }
  | { type: 'success' }
  | { type: 'failure'; message: string }
  | { type: 'reset' };

export function senderReduce(state: SenderState, event: SenderEvent): SenderState {
  switch (event.type) {
    case 'start':
      return state.phase === 'uploading' ? state : { phase: 'uploading', percent: 0 };
    case 'progress':
      return state.phase === 'uploading' ? { phase: 'uploading', percent: Math.max(state.percent, Math.min(100, Math.round(event.fraction * 100))) } : state;
    case 'success':
      return state.phase === 'uploading' ? { phase: 'done' } : state;
    case 'failure':
      return state.phase === 'uploading' ? { phase: 'failed', message: event.message } : state;
    case 'reset':
      return state.phase === 'uploading' ? state : { phase: 'idle' };
  }
}

export const senderBusy = (state: SenderState): boolean => state.phase === 'uploading';
