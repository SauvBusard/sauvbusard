import { readParams } from '../url';
import type { SortKey } from './types';

export const urlState = $state({ search: typeof window === 'undefined' ? '' : window.location.search });

if (typeof window !== 'undefined') {
  const sync = () => {
    urlState.search = window.location.search;
  };
  window.addEventListener('sb:urlchange', sync);
  window.addEventListener('popstate', sync);
}

export function currentParams(): URLSearchParams {
  void urlState.search;
  return readParams();
}

export function param(key: string): string | null {
  return currentParams().get(key);
}

const LEGACY_SORT: Record<string, string> = { departement: 'departement_code', date: 'observed_at', maj: 'updated_at' };

export function parseSort(value: string | null): SortKey[] {
  if (!value) return [];
  return value
    .split(',')
    .filter(Boolean)
    .map((part) => {
      const desc = part.startsWith('-');
      const key = desc ? part.slice(1) : part;
      return { key: LEGACY_SORT[key] ?? key, desc };
    });
}

export function serializeSort(sort: SortKey[]): string | null {
  return sort.length ? sort.map((s) => (s.desc ? `-${s.key}` : s.key)).join(',') : null;
}

export function parseColumns(value: string | null, known: string[], defaults: string[]): string[] {
  if (!value) return defaults;
  const keys = value.split(',').filter((k) => known.includes(k));
  return keys.length ? [...new Set(keys)] : defaults;
}

export function serializeColumns(keys: string[], defaults: string[]): string | null {
  return keys.join(',') === defaults.join(',') ? null : keys.join(',');
}

export function cycleSort(current: SortKey[], key: string, additive: boolean): SortKey[] {
  const index = current.findIndex((s) => s.key === key);
  const existing = index >= 0 ? current[index] : undefined;
  const next: SortKey | null = !existing ? { key, desc: false } : !existing.desc ? { key, desc: true } : null;
  if (additive) {
    const rest = current.filter((s) => s.key !== key);
    return next ? (existing ? current.map((s) => (s.key === key ? next : s)) : [...rest, next]) : rest;
  }
  return next ? [next] : [];
}
