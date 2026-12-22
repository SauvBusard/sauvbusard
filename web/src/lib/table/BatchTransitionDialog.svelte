<script lang="ts">
  import { ApiError } from '../api';
  import { problemMessage } from '../session/problem';
  import { session } from '../session/index.svelte';
  import { trackUnsaved } from '../session/useUnsaved.svelte';
  import Button from '../ui/Button.svelte';
  import Dialog from '../ui/Dialog.svelte';
  import RadioGroup from '../ui/RadioGroup.svelte';
  import TextArea from '../ui/TextArea.svelte';
  import { allowedTransitions, viewerOf } from './access';
  import type { Schema } from '../api/types';
  import { commonTransitions, failureMessage, summarise, transitionOps, undoTransition, type BulkRow, type Failure } from './bulk';
  import { runBatch } from './bulkrun';
  import { fullReference, labelOf, loadFullReference } from './reference.svelte';
  import { BATCH_TRANSITION } from './testids';
  import type { BatchResult } from '../data';

  let {
    open = $bindable(false),
    nests,
    onapplied,
  }: {
    open?: boolean;
    nests: BulkRow[];
    onapplied?: (results: BatchResult[]) => void;
  } = $props();

  let target = $state('');
  let note = $state('');
  let busy = $state(false);
  trackUnsaved(() => false, () => busy);
  let failures = $state<Failure[]>([]);
  let message = $state<string | null>(null);

  const common = $derived.by(() => {
    const ref = fullReference.value;
    if (!ref) return [];
    const viewer = viewerOf(session.me);
    const all = ref.nest_statuses.map((s) => s.code);
    return commonTransitions(nests.map((n) => allowedTransitions(viewer, { ...n, status: n.status ?? '' }, ref.nest_status_transitions, all)));
  });
  const needsNote = $derived(target === 'failed' || target === 'failed_protected');
  const noteError = $derived(needsNote && note.trim() === '' ? 'Indiquez la cause de l’échec' : null);
  const ready = $derived(target !== '' && !noteError);

  $effect(() => {
    if (open) {
      void loadFullReference();
      target = '';
      note = '';
      failures = [];
      message = null;
    }
  });

  async function apply() {
    if (!ready || busy) return;
    busy = true;
    failures = [];
    message = null;
    try {
      const snapshot = nests.map((n) => ({ ...n }));
      const status = labelOf(fullReference.value?.nest_statuses, target);
      const results = await runBatch(
        transitionOps(
          nests.map((n) => n.id),
          target as Schema<'NestStatus'>,
          needsNote ? note.trim() : null,
        ),
        {
          label: `${nests.length} nid${nests.length > 1 ? 's' : ''} passé${nests.length > 1 ? 's' : ''} à « ${status} »`,
          undo: (res) => undoTransition(snapshot, res),
        },
      );
      const { ok, failures: failed } = summarise(results);
      failures = failed;
      if (ok > 0) onapplied?.(results);
      if (!failed.length) open = false;
    } catch (e) {
      message = problemMessage(e);
    } finally {
      busy = false;
    }
  }
</script>

<Dialog bind:open title="Transition de statut" description={`${nests.length} nid${nests.length > 1 ? 's' : ''} sélectionné${nests.length > 1 ? 's' : ''}`} {busy} testid={BATCH_TRANSITION.dialog} width={480}>
  <div class="form">
    {#if common.length === 0}
      <p class="muted">Aucune transition n’est permise pour tous les nids sélectionnés.</p>
    {:else}
      <RadioGroup
        label="Nouveau statut"
        bind:value={target}
        options={common.map((code) => ({ value: code, label: labelOf(fullReference.value?.nest_statuses, code) }))}
        testid="batch_transition.option"
      />
      {#if needsNote}
        <TextArea label="Cause de l’échec" bind:value={note} maxlength={256} required error={noteError} testid={BATCH_TRANSITION.note} />
      {/if}
    {/if}
    {#if message}<p class="error" role="alert">{message}</p>{/if}
    {#if failures.length}
      <div class="error" role="alert">
        <p>{failures.length} échec{failures.length > 1 ? 's' : ''} :</p>
        <ul>
          {#each failures as f (f.id)}
            <li><code>{f.id.slice(0, 8)}</code> {failureMessage(f.code)}</li>
          {/each}
        </ul>
      </div>
    {/if}
  </div>
  {#snippet footer()}
    <Button variant="quiet" onclick={() => (open = false)} disabled={busy}>Annuler</Button>
    <Button variant="primary" loading={busy} disabled={!ready} onclick={apply} testid={BATCH_TRANSITION.apply}>Appliquer</Button>
  {/snippet}
</Dialog>

<style>
  .form {
    display: flex;
    flex-direction: column;
    gap: var(--space-4);
  }
  .muted {
    margin: 0;
    color: var(--text-muted);
  }
  .error {
    margin: 0;
    color: var(--danger);
    font-size: var(--text-sm);
  }
</style>
