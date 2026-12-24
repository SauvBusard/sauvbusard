<script lang="ts">
  import { untrack } from 'svelte';
  import { useQuery } from '../../lib/data';
  import { resetFullReference, loadFullReference, type DepartementRef } from '../../lib/table/reference.svelte';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Checkbox from '../../lib/ui/Checkbox.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatInt } from '../../lib/ui/format';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import PageHead from '../../lib/ui/PageHeader.svelte';
  import { adminMessage, getTerritory, putTerritory, type TerritoryView } from './api';
  import Confirm from './Confirm.svelte';
  import { TID } from './testids';
  import './admin.css';

  const view = useQuery(
    () => 'admin/territory',
    (signal) => getTerritory(undefined, signal),
  );
  const all = useQuery(
    () => 'admin/territory/departements',
    async () => (await loadFullReference())?.departements ?? [],
  );

  let picked = $state<string[]>([]);
  let loadedFor = $state('');
  let search = $state('');
  let preview = $state<TerritoryView | null>(null);
  let previewError = $state<string | null>(null);
  let confirmOpen = $state(false);
  let busy = $state(false);
  let saveError = $state<string | null>(null);

  const current = $derived(view.data?.current.departements ?? []);
  const key = (codes: string[]) => [...codes].sort().join(',');
  const changed = $derived(view.data !== undefined && key(picked) !== key(current));
  const nameOf = (d: DepartementRef) => d.name ?? d.label_fr ?? d.code;

  $effect(() => {
    const data = view.data;
    if (!data) return;
    const signature = key(data.current.departements);
    if (signature === untrack(() => loadedFor)) return;
    loadedFor = signature;
    picked = [...data.current.departements];
  });

  $effect(() => {
    const codes = [...picked];
    if (!view.data || key(codes) === key(untrack(() => current)) || codes.length === 0) {
      preview = null;
      return;
    }
    const controller = new AbortController();
    previewError = null;
    getTerritory(codes, controller.signal).then(
      (v) => (preview = v),
      (e) => {
        if (!controller.signal.aborted) previewError = adminMessage(e);
      },
    );
    return () => controller.abort();
  });

  const shown = $derived.by(() => {
    const q = search.trim().toLowerCase();
    const list = all.data ?? [];
    return q ? list.filter((d) => nameOf(d).toLowerCase().includes(q) || d.code.toLowerCase().startsWith(q)) : list;
  });

  function toggle(code: string) {
    if (picked.includes(code)) {
      if (picked.length > 1) picked = picked.filter((c) => c !== code);
    } else picked = [...picked, code];
  }

  async function save() {
    busy = true;
    saveError = null;
    try {
      const saved = await putTerritory(picked);
      resetFullReference();
      void loadFullReference();
      await view.refresh();
      loadedFor = '';
      confirmOpen = false;
      toast(`Territoire suivi enregistré : ${saved.label_fr}.`, { tone: 'success' });
    } catch (e) {
      saveError = adminMessage(e);
    } finally {
      busy = false;
    }
  }

  const outside = $derived(preview?.outside ?? null);
  const consequence = $derived(
    outside && outside.nests + outside.observations > 0
      ? `${formatInt(outside.nests)} nid${outside.nests > 1 ? 's' : ''} et ${formatInt(outside.observations)} observation${outside.observations > 1 ? 's' : ''} seront hors du territoire. Rien n’est supprimé : leurs auteurs les voient toujours, mais ils sortent des statistiques et des listes par défaut. Les nouvelles saisies hors du territoire seront refusées.`
      : 'Aucune donnée existante ne sort du territoire. Les nouvelles saisies hors du territoire seront refusées.',
  );
</script>

<section class="adm-page" data-testid={TID.territory.screen}>
  <PageHead title="Territoire suivi" lead="Les départements où l’association suit les busards. Le site et l’application ne proposent que ces départements ; une saisie hors territoire est refusée." />

  {#if view.error && !view.data}
    <ErrorState title="Territoire indisponible" message={adminMessage(view.error)} onretry={() => view.refresh()} />
  {:else if view.data}
    <p data-testid={TID.territory.current}>Territoire actuel : <strong>{view.data.current.label_fr}</strong></p>
    <div class="adm-card box">
      <TextField label="Chercher un département" bind:value={search} autocomplete="off" placeholder="Nom ou numéro" testid={TID.territory.search} />
      <ul class="deps" aria-label="Départements français" data-testid={TID.territory.list}>
        {#each shown as d (d.code)}
          <li>
            <Checkbox
              checked={picked.includes(d.code)}
              disabled={picked.length === 1 && picked.includes(d.code)}
              label="{d.code} – {nameOf(d)}"
              onchange={() => toggle(d.code)}
              testid={TID.territory.dep(d.code)}
            />
          </li>
        {:else}
          <li class="muted">Aucun département trouvé.</li>
        {/each}
      </ul>
      <p class="muted" data-testid={TID.territory.selected}>{picked.length} département{picked.length > 1 ? 's' : ''} sélectionné{picked.length > 1 ? 's' : ''}. Au moins un département doit rester.</p>
    </div>
    {#if previewError}<Banner tone="error">{previewError}</Banner>{/if}
    {#if changed && outside}
      <Banner tone={outside.nests + outside.observations > 0 ? 'warning' : 'info'} testid={TID.territory.outside}>{consequence}</Banner>
    {/if}
    <div class="actions">
      <Button variant="primary" disabled={!changed || !preview} onclick={() => (confirmOpen = true)} testid={TID.territory.save}>Enregistrer le territoire</Button>
      <Button disabled={!changed} onclick={() => (picked = [...current])} testid={TID.territory.reset}>Annuler les changements</Button>
    </div>
  {:else}
    <Skeleton variant="rows" rows={8} />
  {/if}
</section>

<Confirm bind:open={confirmOpen} title="Changer le territoire suivi" {consequence} confirmLabel="Enregistrer" {busy} error={saveError} onconfirm={save} />

<style>
  .box {
    display: grid;
    gap: var(--space-3);
    padding: var(--space-4);
  }
  .deps {
    list-style: none;
    margin: 0;
    padding: 0;
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(240px, 1fr));
    gap: var(--space-2) var(--space-4);
    max-height: 360px;
    overflow: auto;
  }
  .actions {
    display: flex;
    gap: var(--space-3);
    flex-wrap: wrap;
  }
  .muted {
    color: var(--text-muted);
    font: var(--text-sm);
    margin: 0;
  }
</style>
