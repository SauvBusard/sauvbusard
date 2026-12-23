import { ApiError } from '../../lib/api';
import { problemMessage } from '../../lib/session/problem';
import { formatDateTime } from '../../lib/ui/format';
import type { ContentVersion, FieldChange } from './api';

export const STALE_MESSAGE = 'Cet élément a changé entre-temps. L’historique est rechargé : vérifiez avant de recommencer.';
export const PREVIEW_OUTDATED_MESSAGE = 'La liste a changé : prévisualisez à nouveau.';
export const UNKNOWN_ACTOR = 'un membre';

const VIA: Record<ContentVersion['via'], string> = {
  app: 'via l’app',
  web: 'via le site',
  token: 'via un jeton',
  admin: 'par l’administration',
  system: 'automatique',
};

export function viaLabel(via: ContentVersion['via']): string {
  return VIA[via] ?? 'automatique';
}

export function actorLabel(version: Pick<ContentVersion, 'actor_pseudonym' | 'kind' | 'via'>): string {
  if (version.actor_pseudonym) return version.actor_pseudonym;
  return version.kind === 'initial' || version.via === 'system' ? 'système' : UNKNOWN_ACTOR;
}

export function whenLabel(createdAt: string): string {
  return formatDateTime(createdAt);
}

export function changeLine(change: Pick<FieldChange, 'label' | 'before_text' | 'after_text'>): string {
  return `${change.label} : ${change.before_text} → ${change.after_text}`;
}

export function changesSummary(changes: readonly Pick<FieldChange, 'label' | 'before_text' | 'after_text'>[]): string {
  return changes.map(changeLine).join(' ; ');
}

export function revertTitle(version: number): string {
  return `Revenir à la version ${version} ?`;
}

export function restoredToast(version: number): string {
  return `Version ${version} restaurée`;
}

export function diffTitle(from: number, current: number | null, to: number): string {
  return to === current ? `Version ${from} → version actuelle` : `Version ${from} → version ${to}`;
}

export function previousVersion(current: number, kind: ContentVersion['kind']): number | null {
  return current > 1 && kind !== 'initial' ? current - 1 : null;
}

export type RevertFailure = { kind: 'stale' | 'is_current' | 'forbidden' | 'precondition' | 'other'; message: string };

export function revertFailure(error: unknown): RevertFailure {
  if (error instanceof ApiError) {
    if (error.status === 412) return { kind: 'stale', message: STALE_MESSAGE };
    if (error.status === 409 && error.code === 'version_is_current') return { kind: 'is_current', message: 'Cette version est déjà le contenu actuel.' };
    if (error.status === 403) return { kind: 'forbidden', message: 'Le retour à une version est réservé aux administrateurs connectés avec la double authentification.' };
    if (error.status === 428) return { kind: 'precondition', message: 'La version actuelle est inconnue : rechargez l’historique.' };
  }
  return { kind: 'other', message: problemMessage(error) };
}

export function bulkFailure(error: unknown): string {
  if (error instanceof ApiError) {
    if (error.status === 409 && error.code === 'preview_outdated') return PREVIEW_OUTDATED_MESSAGE;
    if (error.code === 'too_many_changes') return 'Plus de 5 000 éléments sont concernés : réduisez la période.';
    if (error.status === 403) return 'Réservé aux administrateurs connectés avec la double authentification.';
  }
  return problemMessage(error);
}

export function historyReadFailure(error: unknown): string {
  if (error instanceof ApiError && error.status === 403) {
    return 'L’historique n’est pas accessible avec ce compte (les administrateurs doivent avoir validé la double authentification).';
  }
  if (error instanceof ApiError && error.status === 404) return 'Historique introuvable : l’élément est peut-être à la corbeille.';
  return problemMessage(error);
}

export function countLabel(count: number): string {
  return count === 1 ? '1 élément sera rétabli' : `${count} éléments seront rétablis`;
}

export function confirmBulkLabel(count: number): string {
  return count === 1 ? 'Annuler cette modification' : `Annuler ces ${count} modifications`;
}

export function bulkActionLabel(action: 'revert' | 'trash' | 'restore'): string {
  return action === 'trash' ? 'Mise à la corbeille' : action === 'restore' ? 'Restauration' : 'Retour à la version précédente';
}

const parisDay = new Intl.DateTimeFormat('en-CA', { timeZone: 'Europe/Paris', year: 'numeric', month: '2-digit', day: '2-digit' });

export function todayIso(now: Date = new Date()): string {
  return parisDay.format(now);
}

export const LATER_CHANGES_WARNING = 'D’autres membres ont modifié cet élément après lui : leurs modifications seront aussi annulées.';
