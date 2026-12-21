<script lang="ts">
  import { session } from '../session/index.svelte';
  import Button from '../ui/Button.svelte';
  import ConfirmDialog from '../ui/ConfirmDialog.svelte';
  import Tooltip from '../ui/Tooltip.svelte';
  import { formatInt } from '../ui/format';
  import { toast } from '../ui/toasts.svelte';
  import { canEditNest, canEditObservation, canTrashNest, canTrashObservation, foreignReason, allowedTransitions, viewerOf } from './access';
  import BatchEditDialog from './BatchEditDialog.svelte';
  import BatchTransitionDialog from './BatchTransitionDialog.svelte';
  import { commonTransitions, nounOf, restoreOps, summarise, trashOps, typeOf, type BulkKind, type BulkRow } from './bulk';
  import { runBatch } from './bulkrun';
  import { fullReference, loadFullReference } from './reference.svelte';
  import { ACTIONS } from './testids';

  let {
    kind,
    rows,
    onexport,
    onclear,
    onchanged,
  }: {
    kind: BulkKind;
    rows: BulkRow[];
    onexport: () => void;
    onclear: () => void;
    onchanged?: () => void;
  } = $props();

  let editOpen = $state(false);
  let transitionOpen = $state(false);
  let trashOpen = $state(false);
  let busy = $state(false);

  const viewer = $derived(viewerOf(session.me));
  const count = $derived(rows.length);
  const editForeign = $derived(rows.filter((r) => !(kind === 'observations' ? canEditObservation(viewer, r) : canEditNest(viewer, r))).length);
  const trashForeign = $derived(rows.filter((r) => !(kind === 'observations' ? canTrashObservation(viewer, r) : canTrashNest(viewer, r))).length);
  const transitions = $derived.by(() => {
    const ref = fullReference.value;
    if (kind !== 'nests' || !ref) return [];
    const all = ref.nest_statuses.map((s) => s.code);
    return commonTransitions(rows.map((r) => allowedTransitions(viewer, { ...r, status: r.status ?? '' }, ref.nest_status_transitions, all)));
  });
  const transitionForeign = $derived(rows.filter((r) => !canEditNest(viewer, r)).length);
  const transitionReason = $derived(
    transitionForeign ? foreignReason(transitionForeign) : transitions.length === 0 ? 'Aucune transition commune à tous les nids' : null,
  );

  $effect(() => {
    if (kind === 'nests') void loadFullReference();
  });

  export function requestTrash(): void {
    if (count > 0 && trashForeign === 0) trashOpen = true;
  }

  async function trash() {
    busy = true;
    const type = typeOf(kind);
    const ids = rows.map((r) => r.id);
    try {
      const results = await runBatch(trashOps(type, ids));
      const { ok, failures } = summarise(results);
      const done = results.filter((r) => r.status >= 200 && r.status < 300).map((r) => r.id);
      if (ok > 0) {
        toast(`${formatInt(ok)} ${nounOf(kind, ok)} mis à la corbeille`, {
          tone: 'success',
          undo: async () => {
            try {
              await runBatch(restoreOps(type, done));
              onchanged?.();
            } catch {
              toast('Impossible de restaurer', { tone: 'error' });
            }
          },
        });
        onclear();
        onchanged?.();
      }
      if (failures.length) toast(`${failures.length} élément${failures.length > 1 ? 's' : ''} non mis à la corbeille`, { tone: 'error' });
    } catch {
      toast('Impossible de mettre à la corbeille', { tone: 'error' });
    } finally {
      busy = false;
    }
  }
</script>

<div class="bar" role="toolbar" aria-label="Actions sur la sélection" data-testid={ACTIONS.bar}>
  <span class="count" role="status" aria-live="polite" data-testid={ACTIONS.count}>
    {formatInt(count)} sélectionné{count > 1 ? 's' : ''}
  </span>
  <div class="actions">
    <Button size="sm" variant="secondary" onclick={onexport} testid={ACTIONS.exportCsv}>Exporter CSV</Button>
    {#if editForeign}
      <Tooltip text={foreignReason(editForeign)} placement="bottom">
        <Button size="sm" variant="secondary" disabled testid={ACTIONS.editField}>Modifier un champ</Button>
      </Tooltip>
    {:else}
      <Button size="sm" variant="secondary" onclick={() => (editOpen = true)} testid={ACTIONS.editField}>Modifier un champ</Button>
    {/if}
    {#if kind === 'nests'}
      {#if transitionReason}
        <Tooltip text={transitionReason} placement="bottom">
          <Button size="sm" variant="secondary" disabled testid={ACTIONS.transition}>Transition</Button>
        </Tooltip>
      {:else}
        <Button size="sm" variant="secondary" onclick={() => (transitionOpen = true)} testid={ACTIONS.transition}>Transition</Button>
      {/if}
    {/if}
    {#if trashForeign}
      <Tooltip text={foreignReason(trashForeign)} placement="bottom">
        <Button size="sm" variant="secondary" disabled testid={ACTIONS.trash}>Mettre à la corbeille</Button>
      </Tooltip>
    {:else}
      <Button size="sm" variant="secondary" onclick={() => (trashOpen = true)} testid={ACTIONS.trash}>Mettre à la corbeille</Button>
    {/if}
  </div>
  <Button size="sm" variant="quiet" onclick={onclear} testid={ACTIONS.clear}>Effacer la sélection</Button>
</div>

<BatchEditDialog bind:open={editOpen} {kind} {rows} onapplied={() => onchanged?.()} />
{#if kind === 'nests'}
  <BatchTransitionDialog bind:open={transitionOpen} nests={rows} onapplied={() => onchanged?.()} />
{/if}
<ConfirmDialog
  bind:open={trashOpen}
  title="Mettre à la corbeille"
  message={`Mettre ${formatInt(count)} ${nounOf(kind, count)} à la corbeille ? Vous pourrez les restaurer pendant 90 jours.`}
  confirmLabel="Mettre à la corbeille"
  danger
  {busy}
  onconfirm={trash}
/>

<style>
  .bar {
    display: flex;
    align-items: center;
    gap: var(--space-3);
    height: 40px;
    padding: 0 var(--space-3);
    background: var(--surface-muted);
    border-bottom: 1px solid var(--border);
    font-size: var(--text-sm);
  }
  .count {
    font-weight: 600;
    font-variant-numeric: tabular-nums;
    white-space: nowrap;
  }
  .actions {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    flex: 1;
    min-width: 0;
  }
</style>
