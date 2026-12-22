const isMac = typeof navigator !== 'undefined' && /Mac|iPhone|iPad/.test(navigator.platform || navigator.userAgent);

const NAMES: Record<string, [string, string]> = {
  Mod: [isMac ? '⌘' : 'Ctrl', isMac ? 'Commande' : 'Contrôle'],
  Ctrl: ['Ctrl', 'Contrôle'],
  Shift: ['Maj', 'Majuscule'],
  Alt: [isMac ? '⌥' : 'Alt', 'Alt'],
  Enter: ['Entrée', 'Entrée'],
  Escape: ['Échap', 'Échap'],
  Delete: ['Suppr', 'Suppr'],
  Space: ['Espace', 'Espace'],
  ArrowUp: ['↑', 'flèche haut'],
  ArrowDown: ['↓', 'flèche bas'],
  ArrowLeft: ['←', 'flèche gauche'],
  ArrowRight: ['→', 'flèche droite'],
};

export function formatKeys(keys: string): { keys: string[]; label: string; sequence: boolean } {
  const sequence = keys.includes(' ');
  const tokens = sequence ? keys.split(' ') : keys.split('+');
  const shown = tokens.map((t) => NAMES[t]?.[0] ?? (t.length === 1 ? t.toUpperCase() : t));
  const spoken = tokens.map((t) => NAMES[t]?.[1] ?? t);
  return { keys: shown, label: spoken.join(sequence ? ' puis ' : ' + '), sequence };
}

export function matchesCombo(event: KeyboardEvent, combo: string): boolean {
  const parts = combo.split('+');
  const key = parts.pop()!;
  const mod = parts.includes('Mod');
  const wantCtrl = parts.includes('Ctrl') || (mod && !isMac);
  const wantMeta = mod && isMac;
  if (event.ctrlKey !== wantCtrl || event.metaKey !== wantMeta) return false;
  if (event.altKey !== parts.includes('Alt')) return false;
  if (parts.includes('Shift') !== event.shiftKey && key.length > 1) return false;
  return event.key.toLowerCase() === key.toLowerCase() || event.code === `Key${key.toUpperCase()}`;
}

export function isTypingTarget(target: EventTarget | null): boolean {
  if (!(target instanceof HTMLElement)) return false;
  if (target.isContentEditable) return true;
  if (target instanceof HTMLTextAreaElement || target instanceof HTMLSelectElement) return true;
  if (target instanceof HTMLInputElement) return !['checkbox', 'radio', 'button', 'submit', 'reset', 'range'].includes(target.type);
  return target.closest('[role="combobox"], .cm-editor') !== null;
}

export { isMac };
