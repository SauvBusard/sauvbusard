import { getParam, setParams } from '../lib/url';
import type { PanelKind, PanelTarget } from './types';

const PREFIX: Record<PanelKind, string> = { observation: 'o', nest: 'n', user: 'u', media: 'm' };
const KIND: Record<string, PanelKind> = { o: 'observation', n: 'nest', u: 'user', m: 'media' };

export const panel = $state({
  target: null as PanelTarget | null,
  width: 480,
});

let returnFocus: HTMLElement | null = null;

export function encodeFiche(target: PanelTarget): string {
  return `${PREFIX[target.kind]}:${target.id}`;
}

export function decodeFiche(value: string | null): PanelTarget | null {
  if (!value) return null;
  const [prefix, id] = value.split(':', 2);
  const kind = prefix ? KIND[prefix] : undefined;
  return kind && id ? { kind, id } : null;
}

export function openPanel(target: PanelTarget): void {
  if (!panel.target && document.activeElement instanceof HTMLElement) returnFocus = document.activeElement;
  panel.target = target;
  setParams({ fiche: encodeFiche(target) });
}

export function closePanel(): void {
  if (!panel.target) return;
  panel.target = null;
  setParams({ fiche: null });
  const el = returnFocus;
  returnFocus = null;
  if (el?.isConnected) queueMicrotask(() => el.focus());
}

export function syncPanelFromUrl(): void {
  const next = decodeFiche(getParam('fiche'));
  if (next?.kind !== panel.target?.kind || next?.id !== panel.target?.id) panel.target = next;
}
