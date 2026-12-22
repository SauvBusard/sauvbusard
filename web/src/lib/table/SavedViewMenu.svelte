<script lang="ts">
  import ChevronDownIcon from '@lucide/svelte/icons/chevron-down';
  import StarIcon from '@lucide/svelte/icons/star';
  import Trash2Icon from '@lucide/svelte/icons/trash-2';
  import { ApiError, problemMessage } from '../session/index.svelte';
  import Button from '../ui/Button.svelte';
  import Checkbox from '../ui/Checkbox.svelte';
  import ConfirmDialog from '../ui/ConfirmDialog.svelte';
  import Dialog from '../ui/Dialog.svelte';
  import Menu, { type MenuItem } from '../ui/Menu.svelte';
  import TextField from '../ui/TextField.svelte';
  import { toast } from '../ui/toasts.svelte';
  import { currentParams } from './urlstate.svelte';
  import { VIEWS } from './testids';
  import {
    MAX_STATE,
    applyViewState,
    deleteView,
    loadViews,
    matchingView,
    saveView,
    savedViews,
    viewState,
    viewsFor,
    type ViewEntry,
    type ViewKind,
  } from './views.svelte';

  let { kind }: { kind: ViewKind } = $props();

  let saving = $state(false);
  let name = $state('');
  let pinned = $state(false);
  let busy = $state(false);
  let toDelete = $state<ViewEntry | null>(null);
  let confirmOpen = $state(false);

  const viewNow = $derived(viewState(currentParams()));
  const entries = $derived(viewsFor(kind, savedViews.items));
  const current = $derived(matchingView(entries, viewNow));
  const nameError = $derived(name.trim().length === 0 ? 'Donnez un nom à la vue' : name.length > 80 ? '80 caractères au plus' : null);
  const tooLong = $derived(viewNow.length > MAX_STATE);

  $effect(() => {
    if (savedViews.status === 'idle') void loadViews();
  });

  const items = $derived.by<MenuItem[]>(() => {
    const list: MenuItem[] = entries.map((e, i) => ({
      id: e.id,
      label: e.name,
      checked: current?.id === e.id,
      separatorBefore: !e.builtin && entries[i - 1]?.builtin === true,
      testid: VIEWS.item(e.id),
      onselect: () => applyViewState(e.state),
    }));
    for (const e of entries.filter((v) => !v.builtin)) {
      list.push({
        id: `remove:${e.id}`,
        label: `Supprimer « ${e.name} »`,
        icon: Trash2Icon,
        danger: true,
        separatorBefore: e === entries.find((v) => !v.builtin),
        testid: VIEWS.remove(e.id),
        onselect: () => {
          toDelete = e;
          confirmOpen = true;
        },
      });
    }
    list.push({
      id: 'save',
      label: 'Enregistrer la vue…',
      icon: StarIcon,
      separatorBefore: true,
      disabled: tooLong,
      testid: VIEWS.save,
      onselect: () => {
        name = '';
        pinned = false;
        saving = true;
      },
    });
    return list;
  });

  async function confirmSave() {
    if (nameError || busy) return;
    busy = true;
    try {
      await saveView({ kind, name: name.trim(), state: viewNow, pinned });
      toast(`Vue « ${name.trim()} » enregistrée`, { tone: 'success' });
      saving = false;
    } catch (e) {
      toast(e instanceof ApiError ? problemMessage(e) : 'Impossible d’enregistrer la vue', { tone: 'error' });
    } finally {
      busy = false;
    }
  }

  async function confirmDelete() {
    const target = toDelete;
    if (!target) return;
    try {
      await deleteView(target.id);
      toast(`Vue « ${target.name} » supprimée`);
    } catch {
      toast('Impossible de supprimer la vue', { tone: 'error' });
    }
  }
</script>

<Menu {items} label="Vues enregistrées" align="start" testid="views.list">
  {#snippet trigger({ props })}
    <Button variant="secondary" size="sm" iconEnd={ChevronDownIcon} testid={VIEWS.menu} {...props}>
      Vue : {current?.name ?? 'Toutes'}
    </Button>
  {/snippet}
</Menu>

<Dialog bind:open={saving} title="Enregistrer la vue" description="Filtres, tri, colonnes et partage de l’écran actuel." {busy} testid={VIEWS.dialog} width={440}>
  <div class="form">
    <TextField label="Nom de la vue" bind:value={name} maxlength={80} required error={name !== '' ? nameError : null} testid={VIEWS.name} data-autofocus autocomplete="off" />
    <Checkbox bind:checked={pinned} label="Épingler dans la barre latérale" testid={VIEWS.pinned} />
  </div>
  {#snippet footer()}
    <Button variant="quiet" onclick={() => (saving = false)} disabled={busy}>Annuler</Button>
    <Button variant="primary" loading={busy} disabled={!!nameError} onclick={confirmSave} testid={VIEWS.confirm}>Enregistrer</Button>
  {/snippet}
</Dialog>

<ConfirmDialog
  bind:open={confirmOpen}
  title="Supprimer la vue"
  message={`Supprimer la vue « ${toDelete?.name ?? ''} » ? Les données ne sont pas touchées.`}
  confirmLabel="Supprimer"
  danger
  onconfirm={confirmDelete}
  testid="views.delete_confirm"
/>

<style>
  .form {
    display: flex;
    flex-direction: column;
    gap: var(--space-4);
  }
</style>
