interface Source {
  dirty: () => boolean;
  inFlight: () => boolean;
}

const sources = new Set<Source>();

export function registerUnsaved(dirty: () => boolean, inFlight: () => boolean = () => false): () => void {
  const source = { dirty, inFlight };
  sources.add(source);
  return () => sources.delete(source);
}

export function hasUnsavedWork(): boolean {
  for (const source of sources) if (source.dirty() || source.inFlight()) return true;
  return false;
}

export function hasLeavingWork(): boolean {
  for (const source of sources) if (source.dirty() && !source.inFlight()) return true;
  return false;
}

export const LEAVE_MESSAGE = 'Des modifications ne sont pas enregistrées. Quitter cette page les perdra.';

export function guardedPop(dirty: boolean, confirmLeave: () => boolean): 'stay' | 'leave' {
  return dirty && !confirmLeave() ? 'stay' : 'leave';
}
