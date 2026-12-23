export type TrashType = 'observation' | 'nest' | 'nest_visit' | 'nest_chick' | 'photo' | 'video' | 'field_day';

export interface TrashItem {
  type: TrashType;
  id: string;
  author_id: string | null;
  author_pseudonym: string | null;
  label: string;
  deleted_at: string;
  purge_at: string;
  parent_type: 'observation' | 'nest' | null;
  parent_id: string | null;
  children_count?: number;
  bytes?: number | null;
  url_thumb?: string | null;
}

export const TYPE_LABELS: Record<TrashType, string> = {
  observation: 'Observation',
  nest: 'Nid',
  nest_visit: 'Visite de nid',
  nest_chick: 'Poussin',
  photo: 'Photo',
  video: 'Vidéo',
  field_day: 'Journée de terrain',
};

const DAY = 86_400_000;

export function daysLeft(purgeAt: string, now: number = Date.now()): number {
  return Math.max(0, Math.ceil((Date.parse(purgeAt) - now) / DAY));
}

export function daysLeftLabel(days: number): string {
  if (days <= 0) return 'Effacement imminent';
  if (days === 1) return '1 jour';
  return `${days} jours`;
}

export function urgency(days: number): 'danger' | 'warning' | 'neutral' {
  if (days <= 3) return 'danger';
  if (days <= 14) return 'warning';
  return 'neutral';
}

export const itemKey = (item: Pick<TrashItem, 'type' | 'id'>): string => `${item.type}:${item.id}`;

export function restoreOrder(items: TrashItem[]): TrashItem[] {
  const ids = new Set(items.map((i) => i.id));
  const roots = items.filter((i) => !i.parent_id || !ids.has(i.parent_id));
  const children = items.filter((i) => i.parent_id && ids.has(i.parent_id));
  return [...roots, ...children];
}

export function restoreErrorMessage(status: number, code: string): string {
  if (status === 422) return 'Restaurez d’abord l’élément parent.';
  if (status === 403) return 'Vous ne pouvez pas restaurer cet élément (retiré par la modération ?).';
  if (status === 404) return 'Cet élément n’existe plus : il a peut-être été effacé.';
  return code === 'network' ? 'Connexion impossible au serveur.' : 'La restauration a échoué.';
}

export function childrenNote(count: number | null | undefined): string {
  if (!count || count < 1) return '';
  return count === 1 ? 'avec 1 visite ou poussin' : `avec ${count} visites et poussins`;
}

export function trashLabel(item: Pick<TrashItem, 'label' | 'children_count'>): string {
  const note = childrenNote(item.children_count);
  return note ? `${item.label} (${note})` : item.label;
}
