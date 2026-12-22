import { prefs, setDensity } from '../../app/prefs.svelte';
import { setParams } from '../url';
import { currentParams, parseColumns, parseSort, serializeColumns, serializeSort } from './urlstate.svelte';
import type { ColumnDef, Density, SortKey } from './types';

export function createTablePrefs<R>(kind: string, columns: ColumnDef<R>[]) {
  const known = columns.map((c) => c.key);
  const defaults = columns.filter((c) => c.defaultVisible).map((c) => c.key);
  const storeKey = `sb.u.grid.${kind}.widths`;
  const widths = $state<Record<string, number>>(load());

  function load(): Record<string, number> {
    try {
      return JSON.parse(localStorage.getItem(storeKey) ?? '{}') as Record<string, number>;
    } catch {
      return {};
    }
  }

  return {
    defaults,
    get visible(): string[] {
      return parseColumns(currentParams().get('cols'), known, defaults);
    },
    get sort(): SortKey[] {
      return parseSort(currentParams().get('tri')).filter((s) => known.includes(s.key));
    },
    get density(): Density {
      return prefs.density;
    },
    widths,
    setVisible(next: string[]) {
      setParams({ cols: serializeColumns(next, defaults) });
    },
    setSort(next: SortKey[]) {
      setParams({ tri: serializeSort(next) });
    },
    setDensity(next: Density) {
      setDensity(next);
    },
    setWidth(key: string, width: number) {
      widths[key] = Math.round(width);
      try {
        localStorage.setItem(storeKey, JSON.stringify(widths));
      } catch {
        return;
      }
    },
  };
}
