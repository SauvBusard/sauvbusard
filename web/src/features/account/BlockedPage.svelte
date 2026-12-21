<script lang="ts">
  import EyeOffIcon from '@lucide/svelte/icons/eye-off';
  import { api } from '../../lib/api';
  import { invalidate, useQuery } from '../../lib/data/index.svelte';
  import { problemMessage } from '../../lib/session/index.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatDate } from '../../lib/ui/format';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import AccountLayout from './AccountLayout.svelte';
  import { TID } from './testids';

  interface Block {
    user_id: string;
    pseudonym: string | null;
    created_at: string;
  }

  const query = useQuery(
    () => 'blocks:mine',
    (signal) => api<Block[]>('/me/blocks', { signal }),
  );
  const blocks = $derived(query.data ?? []);
  let pending = $state<string | null>(null);

  async function unblock(block: Block) {
    pending = block.user_id;
    try {
      await api(`/me/blocks/${block.user_id}`, { method: 'DELETE' });
      await invalidate('blocks');
      toast(`${block.pseudonym ?? 'Cet utilisateur'} n’est plus masqué.`, {
        tone: 'success',
        undo: async () => {
          await api(`/me/blocks/${block.user_id}`, { method: 'PUT' });
          await invalidate('blocks');
        },
      });
    } catch (e) {
      toast(problemMessage(e), { tone: 'error' });
    } finally {
      pending = null;
    }
  }
</script>

<AccountLayout title="Utilisateurs masqués" lead="Leurs observations, notes et médias sont cachés pour vous seul. La personne n’est jamais prévenue.">
  {#if query.error && !query.data}
    <ErrorState message="La liste n’a pas pu être chargée." onretry={() => query.refresh()} />
  {:else if !query.data}
    <Skeleton variant="rows" rows={3} />
  {:else if blocks.length === 0}
    <EmptyState title="Aucun utilisateur masqué" text="Vous pouvez masquer un utilisateur depuis son profil ou depuis le menu d’une observation." icon={EyeOffIcon} testid={TID.blocked.empty} />
  {:else}
    <ul class="list">
      {#each blocks as block (block.user_id)}
        <li data-testid={TID.blocked.row(block.user_id)}>
          <div class="who">
            <span class="name">{block.pseudonym ?? 'Compte supprimé'}</span>
            <span class="muted since">Masqué depuis le {formatDate(block.created_at)}</span>
          </div>
          <Button size="sm" variant="secondary" loading={pending === block.user_id} onclick={() => unblock(block)} testid={TID.blocked.unblock(block.user_id)}>Ne plus masquer</Button>
        </li>
      {/each}
    </ul>
  {/if}
</AccountLayout>

<style>
  .list {
    margin: 0;
    padding: 0;
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
    list-style: none;
  }
  li {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: var(--space-4);
    min-height: 48px;
    padding: var(--space-2) var(--space-4);
    border-bottom: 1px solid var(--border);
  }
  li:last-child {
    border-bottom: 0;
  }
  .who {
    display: grid;
  }
  .name {
    font-weight: 600;
  }
  .since {
    font: var(--text-sm);
  }
</style>
