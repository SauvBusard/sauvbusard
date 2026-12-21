import { untrack } from 'svelte';
import { prefs, setDensity } from '../../../app/prefs.svelte';
import { sortRows } from '../../../lib/table/model';
import { DENSITY_METRICS, type ColumnDef, type Density, type SortKey } from '../../../lib/table/types';

type Cell = string | number | null;

export function col<R>(key: string, label: string, width: number, value: (r: R) => Cell, o: Partial<ColumnDef<R>> = {}): ColumnDef<R> {
  return {
    key,
    label,
    width,
    defaultVisible: true,
    value,
    text: (r) => {
      const v = value(r);
      return v === null || v === '' ? '—' : String(v);
    },
    ...o,
  };
}

export function gridHeight(count: number, density: Density, maxRows = 12): number {
  const m = DENSITY_METRICS[density];
  return m.header + Math.max(Math.min(count, maxRows), 1) * m.row + 38;
}

export function createGrid<R>(columns: () => ColumnDef<R>[], initialSort: SortKey[] = []) {
  const defaults = columns().filter((c) => c.defaultVisible).map((c) => c.key);
  let visible = $state(defaults);
  let sort = $state<SortKey[]>(initialSort);
  return {
    defaults,
    get visible() {
      return visible;
    },
    get sort() {
      return sort;
    },
    get density(): Density {
      return prefs.density;
    },
    setVisible(next: string[]) {
      visible = next;
    },
    setSort(next: SortKey[]) {
      sort = next;
    },
    setDensity,
    sorted(rows: R[]): R[] {
      return sortRows(rows, columns(), sort);
    },
  };
}

export function aliasChecks(testid: (rowId: string) => string, selectAll?: string) {
  return (root: HTMLElement) => {
    const apply = () => {
      for (const row of root.querySelectorAll<HTMLElement>('[data-row-id]')) {
        row.querySelector('input[data-check]')?.setAttribute('data-testid', testid(row.dataset.rowId!));
      }
      if (selectAll) root.querySelector('.head input[data-check]')?.setAttribute('data-testid', selectAll);
    };
    apply();
    const observer = new MutationObserver(apply);
    observer.observe(root, { childList: true, subtree: true });
    return () => observer.disconnect();
  };
}

export function stopActivation(e: KeyboardEvent) {
  if (e.key === 'Enter' || e.key === ' ') e.stopPropagation();
}

export function defaultActive(ids: () => string[], get: () => string | null, set: (id: string | null) => void) {
  $effect(() => {
    const list = ids();
    untrack(() => {
      const current = get();
      if (current === null || !list.includes(current)) set(list[0] ?? null);
    });
  });
}
