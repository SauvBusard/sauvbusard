import { api } from '../api';

interface SectorCollection {
  features: { id: string; properties: { name: string } }[];
}

export const sectors = $state<{ names: Record<string, string>; status: 'idle' | 'loading' | 'ready' | 'error' }>({
  names: {},
  status: 'idle',
});

let started: Promise<void> | null = null;

export function loadSectors(): Promise<void> {
  started ??= (async () => {
    sectors.status = 'loading';
    try {
      const collection = await api<SectorCollection>('/sectors');
      sectors.names = Object.fromEntries(collection.features.map((f) => [f.id, f.properties.name]));
      sectors.status = 'ready';
    } catch {
      sectors.status = 'error';
      started = null;
    }
  })();
  return started;
}

export function sectorName(id: string | null | undefined, fallback = '–'): string {
  if (!id) return fallback;
  if (sectors.status === 'idle') queueMicrotask(() => void loadSectors());
  return sectors.names[id] ?? (sectors.status === 'ready' ? id.slice(0, 8) : '…');
}

export function sectorOptions(): { value: string; label: string }[] {
  return Object.entries(sectors.names)
    .map(([value, label]) => ({ value, label }))
    .sort((a, b) => a.label.localeCompare(b.label, 'fr'));
}
