import { mount, unmount, type Component } from 'svelte';
import { ApiError } from '../../lib/api';
import { invalidate } from '../../lib/data';
import { problemMessage } from '../../lib/session/index.svelte';
import { toast } from '../../lib/ui/toasts.svelte';
import { deleteBlock, listBlocks, putBlock } from './api';
import type { ReportTargetType } from './logic';

export type { ReportTargetType } from './logic';

export interface ReportTarget {
  type: ReportTargetType;
  id: string;
  authorId?: string | null;
  label?: string;
}

const BLOCK_COLLECTIONS = ['users', 'observations', 'nests', 'nest_visits', 'nest_chicks', 'photos', 'videos', 'media', 'me'];

function present<P extends Record<string, unknown>>(component: Component<any>, props: P): () => void {
  const host = document.createElement('div');
  document.body.appendChild(host);
  const instance = mount(component, { target: host, props });
  return () => {
    void unmount(instance);
    host.remove();
  };
}

export async function openReportDialog(target: ReportTarget): Promise<boolean> {
  const { default: ReportDialog } = await import('./ReportDialog.svelte');
  return new Promise((resolve) => {
    const close = present(ReportDialog, {
      target,
      onblock: (userId: string) => setBlocked(userId, true),
      onfinish: (sent: boolean) => {
        close();
        resolve(sent);
      },
    });
  });
}

async function confirmBlock(): Promise<boolean> {
  const { default: BlockDialog } = await import('./BlockDialog.svelte');
  return new Promise((resolve) => {
    const close = present(BlockDialog, {
      onfinish: (confirmed: boolean) => {
        close();
        resolve(confirmed);
      },
    });
  });
}

async function refreshViews(): Promise<void> {
  await Promise.all(BLOCK_COLLECTIONS.map((c) => invalidate(c)));
  await invalidate('blocks');
}

async function setBlocked(userId: string, blocked: boolean): Promise<boolean> {
  try {
    if (blocked) await putBlock(userId);
    else await deleteBlock(userId);
  } catch (e) {
    toast(e instanceof ApiError && e.status === 422 ? 'Impossible de masquer cet utilisateur.' : problemMessage(e), { tone: 'error' });
    return !blocked;
  }
  await refreshViews();
  toast(blocked ? 'Utilisateur masqué.' : 'Utilisateur de nouveau visible.', {
    tone: 'success',
    undo: async () => {
      await (blocked ? deleteBlock(userId) : putBlock(userId));
      await refreshViews();
    },
  });
  return blocked;
}

export async function toggleBlock(userId: string): Promise<boolean> {
  let blocked: boolean;
  try {
    blocked = (await listBlocks()).some((b) => b.user_id === userId);
  } catch (e) {
    toast(problemMessage(e), { tone: 'error' });
    return false;
  }
  if (blocked) return setBlocked(userId, false);
  if (!(await confirmBlock())) return false;
  return setBlocked(userId, true);
}
