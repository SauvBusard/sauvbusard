import { invalidate, mutate, type BatchOperation } from '../data';
import { toast } from '../ui/toasts.svelte';

export const MEDIA_CHANGED = 'sb:media-changed';

export interface TrashTarget {
  kind: 'photo' | 'video';
  id: string;
}

function applied(status: unknown): boolean {
  return status === 'applied' || (typeof status === 'number' && status >= 200 && status < 300);
}

function notify(): void {
  window.dispatchEvent(new CustomEvent(MEDIA_CHANGED));
  void invalidate('media');
}

export async function trashMedia(targets: TrashTarget[]): Promise<string[]> {
  const ops: BatchOperation[] = targets.map((t) => ({ op: 'delete', type: t.kind, id: t.id }));
  const results = await mutate(ops);
  const done = new Set(results.filter((r) => applied(r.status)).map((r) => r.id));
  const moved = targets.filter((t) => done.has(t.id));
  if (moved.length === 0) {
    toast('Impossible de mettre à la corbeille.', { tone: 'error' });
    return [];
  }
  notify();
  toast(moved.length === 1 ? 'Média mis à la corbeille' : `${moved.length} médias mis à la corbeille`, {
    undo: async () => {
      await mutate(moved.map((t) => ({ op: 'restore', type: t.kind, id: t.id })));
      notify();
    },
  });
  return moved.map((t) => t.id);
}
