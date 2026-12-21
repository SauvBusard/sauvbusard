<script lang="ts">
  import BookmarkIcon from '@lucide/svelte/icons/bookmark';
  import PencilIcon from '@lucide/svelte/icons/pencil';
  import PinIcon from '@lucide/svelte/icons/pin';
  import Trash2Icon from '@lucide/svelte/icons/trash-2';
  import { href } from '../../app/router.svelte';
  import { api } from '../../lib/api';
  import { invalidate, useQuery } from '../../lib/data/index.svelte';
  import { problemMessage } from '../../lib/session/index.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import ConfirmDialog from '../../lib/ui/ConfirmDialog.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatDate } from '../../lib/ui/format';
  import IconButton from '../../lib/ui/IconButton.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import AccountLayout from './AccountLayout.svelte';
  import FormError from './FormError.svelte';
  import { VIEW_KIND_LABELS, viewHref } from './labels';
  import { TID } from './testids';

  interface SavedView {
    id: string;
    kind: string;
    name: string;
    state: string;
    pinned?: boolean;
    created_at: string;
    updated_at: string;
  }

  const query = useQuery(
    () => 'views:mine',
    (signal) => api<SavedView[]>('/me/views', { signal }),
  );
  const views = $derived(query.data ?? []);

  let renaming = $state<SavedView | null>(null);
  let renameOpen = $state(false);
  let name = $state('');
  let removing = $state<SavedView | null>(null);
  let removeOpen = $state(false);
  let busy = $state(false);
  let error = $state<string | null>(null);

  function put(view: SavedView, changes: Partial<Pick<SavedView, 'name' | 'pinned'>>) {
    return api<SavedView>(`/me/views/${view.id}`, {
      method: 'PUT',
      body: { kind: view.kind, name: view.name, state: view.state, pinned: view.pinned ?? false, ...changes },
    });
  }

  async function togglePin(view: SavedView) {
    try {
      await put(view, { pinned: !view.pinned });
      await invalidate('views');
    } catch (e) {
      toast(problemMessage(e), { tone: 'error' });
    }
  }

  function startRename(view: SavedView) {
    renaming = view;
    name = view.name;
    error = null;
    renameOpen = true;
  }

  async function rename() {
    if (!renaming || busy || !name.trim()) return;
    busy = true;
    error = null;
    try {
      await put(renaming, { name: name.trim() });
      await invalidate('views');
      renameOpen = false;
    } catch (e) {
      error = problemMessage(e);
    } finally {
      busy = false;
    }
  }

  async function remove() {
    const view = removing;
    if (!view) return;
    busy = true;
    try {
      await api(`/me/views/${view.id}`, { method: 'DELETE' });
      await invalidate('views');
      toast(`Vue « ${view.name} » supprimée.`, {
        undo: async () => {
          await put(view, {});
          await invalidate('views');
        },
      });
    } catch (e) {
      toast(problemMessage(e), { tone: 'error' });
    } finally {
      busy = false;
    }
  }
</script>

<AccountLayout title="Vues enregistrées" lead="Vos filtres et requêtes favoris. Une vue épinglée apparaît dans la barre latérale." wide>
  {#if query.error && !query.data}
    <ErrorState message="Vos vues n’ont pas pu être chargées." onretry={() => query.refresh()} />
  {:else if !query.data}
    <Skeleton variant="rows" rows={5} />
  {:else if views.length === 0}
    <EmptyState title="Aucune vue enregistrée" text="Depuis une carte, un tableau ou l’atelier SQL, utilisez l’étoile pour enregistrer l’état courant." icon={BookmarkIcon} testid={TID.views.empty} />
  {:else}
    <div class="table">
      <table>
        <thead>
          <tr><th>Nom</th><th>Écran</th><th class="date">Modifiée</th><th class="actions"><span class="sr-only">Actions</span></th></tr>
        </thead>
        <tbody>
          {#each views as view (view.id)}
            <tr data-testid={TID.views.row(view.id)}>
              <td class="name">
                {#if viewHref(view.kind, view.state)}<a href={href(viewHref(view.kind, view.state) ?? '/')} data-testid={TID.views.open(view.id)}>{view.name}</a>{:else}{view.name}{/if}
              </td>
              <td class="muted">{VIEW_KIND_LABELS[view.kind] ?? view.kind}</td>
              <td class="date tnum">{formatDate(view.updated_at)}</td>
              <td class="actions">
                <IconButton icon={PinIcon} label={view.pinned ? 'Désépingler' : 'Épingler à la barre latérale'} size="sm" pressed={!!view.pinned} onclick={() => togglePin(view)} testid={TID.views.pin(view.id)} />
                <IconButton icon={PencilIcon} label="Renommer" size="sm" onclick={() => startRename(view)} testid={TID.views.rename(view.id)} />
                <IconButton icon={Trash2Icon} label="Supprimer" size="sm" onclick={() => { removing = view; removeOpen = true; }} testid={TID.views.remove(view.id)} />
              </td>
            </tr>
          {/each}
        </tbody>
      </table>
    </div>
  {/if}
</AccountLayout>

<Dialog bind:open={renameOpen} title="Renommer la vue" width={440} {busy}>
  <form id="rename-view" onsubmit={(e) => { e.preventDefault(); void rename(); }}>
    <FormError message={error} />
    <TextField label="Nom" bind:value={name} maxlength={80} testid={TID.views.name} required data-autofocus />
  </form>
  {#snippet footer()}
    <Button variant="secondary" disabled={busy} onclick={() => (renameOpen = false)}>Annuler</Button>
    <Button type="submit" form="rename-view" variant="primary" loading={busy} disabled={!name.trim()} testid={TID.views.renameSubmit}>Renommer</Button>
  {/snippet}
</Dialog>

<ConfirmDialog bind:open={removeOpen} title="Supprimer la vue" message={`La vue « ${removing?.name ?? ''} » sera supprimée. Vous pourrez l’annuler quelques secondes.`} confirmLabel="Supprimer" danger {busy} onconfirm={remove} />

<style>
  form {
    display: grid;
    gap: var(--space-3);
  }
  .table {
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
    overflow: hidden;
  }
  table {
    width: 100%;
    border-collapse: collapse;
  }
  th {
    height: var(--head-h);
    padding: 0 var(--row-pad);
    border-bottom: 1px solid var(--border);
    background: var(--surface-muted);
    color: var(--text-muted);
    font: var(--text-xs);
    letter-spacing: 0.04em;
    text-align: left;
    text-transform: uppercase;
  }
  td {
    height: var(--row-h);
    padding: 0 var(--row-pad);
    border-bottom: 1px solid var(--border);
    font-size: var(--row-font);
  }
  tbody tr:last-child td {
    border-bottom: 0;
  }
  tbody tr:hover {
    background: var(--hover);
  }
  .name {
    max-width: 0;
    width: 50%;
    overflow: hidden;
    font-weight: 500;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .date {
    width: 1%;
    white-space: nowrap;
  }
  .actions {
    width: 1%;
    white-space: nowrap;
    text-align: right;
  }
</style>
