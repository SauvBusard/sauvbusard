export type SelectionKind = 'observation' | 'nest';

export interface SelectionItem {
  kind: SelectionKind;
  id: string;
}

export const selection = $state({
  ids: [] as string[],
  hoverId: null as string | null,
});

export function selectionKey(item: SelectionItem): string {
  return `${item.kind === 'observation' ? 'o' : 'n'}:${item.id}`;
}

export function setSelection(keys: string[]): void {
  selection.ids = [...new Set(keys)];
}

export function toggleSelection(key: string): void {
  selection.ids = selection.ids.includes(key) ? selection.ids.filter((k) => k !== key) : [...selection.ids, key];
}

export function clearSelection(): void {
  selection.ids = [];
}

export function setHover(key: string | null): void {
  selection.hoverId = key;
}
