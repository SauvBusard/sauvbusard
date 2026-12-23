import type { Stored, TaskId } from './state';

export interface TaskDef {
  id: TaskId;
  label: string;
  hint: string;
  keys?: string;
}

export const TASKS: TaskDef[] = [
  { id: 'basics', label: 'Suivre la prise en main', hint: 'Deux minutes sur les vraies pages.' },
  { id: 'palette', label: 'Ouvrir la palette de commandes', hint: 'Pages, actions, nids, marques.', keys: 'Mod+K' },
  { id: 'panel', label: 'Ouvrir une fiche', hint: 'Un clic sur un point ou une ligne.' },
  { id: 'record', label: 'Enregistrer une observation ou un nid', hint: 'Un exercice d’abord, si vous voulez.' },
  { id: 'sql', label: 'Lancer une requête dans l’atelier SQL', hint: 'Ctrl Entrée exécute.' },
  { id: 'mfa', label: 'Activer la double authentification', hint: 'Votre compte ouvre l’accès à des nids.' },
];

export interface Facts {
  totpEnabled: boolean;
}

export function doneTasks(store: Stored, facts: Facts): Set<TaskId> {
  const done = new Set<TaskId>(store.tasks);
  if (facts.totpEnabled) done.add('mfa');
  return done;
}

export function progress(store: Stored, facts: Facts): { done: number; total: number; complete: boolean } {
  const done = TASKS.filter((t) => doneTasks(store, facts).has(t.id)).length;
  return { done, total: TASKS.length, complete: done === TASKS.length };
}

export function showDock(store: Stored, facts: Facts, auto: boolean, approved: boolean): boolean {
  return auto && approved && store.welcomed && !store.dismissed && !progress(store, facts).complete;
}
