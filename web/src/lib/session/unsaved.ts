const sources = new Set<() => boolean>();

export function registerUnsaved(source: () => boolean): () => void {
  sources.add(source);
  return () => sources.delete(source);
}

export function hasUnsavedWork(): boolean {
  for (const source of sources) if (source()) return true;
  return false;
}

export const LEAVE_MESSAGE = 'Des modifications ne sont pas enregistrées. Quitter cette page les perdra.';

export function guardedPop(dirty: boolean, confirmLeave: () => boolean): 'stay' | 'leave' {
  return dirty && !confirmLeave() ? 'stay' : 'leave';
}
