<script lang="ts">
  import { ApiError } from '../api';
  import Button from '../ui/Button.svelte';
  import Dialog from '../ui/Dialog.svelte';
  import NumberField from '../ui/NumberField.svelte';
  import Select from '../ui/Select.svelte';
  import { toast } from '../ui/toasts.svelte';
  import {
    BATCH_FIELDS,
    failureMessage,
    fieldChangeOps,
    nounOf,
    parseValue,
    previewText,
    summarise,
    typeOf,
    undoFieldChange,
    type BulkKind,
    type BulkRow,
    type Failure,
  } from './bulk';
  import { runBatch } from './bulkrun';
  import { loadFullReference } from './reference.svelte';
  import { BATCH_EDIT } from './testids';
  import type { BatchResult } from '../data';

  let {
    open = $bindable(false),
    kind,
    rows,
    onapplied,
  }: {
    open?: boolean;
    kind: BulkKind;
    rows: BulkRow[];
    onapplied?: (results: BatchResult[]) => void;
  } = $props();

  const fields = $derived(BATCH_FIELDS[kind]);
  let fieldKey = $state('');
  let raw = $state('');
  let number = $state<number | null>(null);
  let busy = $state(false);
  let failures = $state<Failure[]>([]);
  let message = $state<string | null>(null);

  const field = $derived(fields.find((f) => f.key === fieldKey));
  const text = $derived(field?.kind === 'integer' ? (number === null ? '' : String(number)) : raw);
  const parsed = $derived(field ? parseValue(field, text) : null);
  const options = $derived(
    field?.kind === 'boolean'
      ? [
          { value: 'true', label: 'Oui' },
          { value: 'false', label: 'Non' },
        ]
      : (field?.options?.() ?? []),
  );
  const preview = $derived(field && parsed && !parsed.error ? previewText(kind, rows, field, parsed.value) : null);

  $effect(() => {
    if (open) {
      void loadFullReference();
      fieldKey = fields[0]?.key ?? '';
      raw = '';
      number = null;
      failures = [];
      message = null;
    }
  });

  $effect(() => {
    void fieldKey;
    raw = '';
    number = null;
  });

  async function apply() {
    if (!field || !parsed || parsed.error || busy) return;
    busy = true;
    failures = [];
    message = null;
    const type = typeOf(kind);
    try {
      const results = await runBatch(fieldChangeOps(type, rows, field.key, parsed.value));
      const { ok, failures: failed } = summarise(results);
      failures = failed;
      if (ok > 0) {
        const undoOps = undoFieldChange(type, rows, field.key, results);
        toast(`${ok} ${nounOf(kind, ok)} modifié${ok > 1 ? 's' : ''}`, {
          tone: 'success',
          undo: async () => {
            try {
              await runBatch(undoOps);
            } catch {
              toast('Impossible d’annuler la modification', { tone: 'error' });
            }
          },
        });
        onapplied?.(results);
      }
      if (!failed.length) open = false;
    } catch (e) {
      message = e instanceof ApiError && e.status === 0 ? 'Connexion impossible au serveur.' : e instanceof Error ? e.message : 'Échec de la modification';
    } finally {
      busy = false;
    }
  }
</script>

<Dialog bind:open title="Modifier un champ" description={`${rows.length} ${nounOf(kind, rows.length)} sélectionné${rows.length > 1 ? 's' : ''}`} {busy} testid={BATCH_EDIT.dialog} width={480}>
  <div class="form">
    <Select label="Champ" bind:value={fieldKey} options={fields.map((f) => ({ value: f.key, label: f.label }))} testid={BATCH_EDIT.field} />
    {#if field?.kind === 'integer'}
      <NumberField label="Nouvelle valeur" bind:value={number} min={field.min} max={field.max} step={1} testid={BATCH_EDIT.value} error={text !== '' && parsed?.error ? parsed.error : null} />
    {:else if field}
      <Select label="Nouvelle valeur" bind:value={raw} {options} placeholder="Choisir…" testid={BATCH_EDIT.value} />
    {/if}
    <p class="preview" aria-live="polite" data-testid={BATCH_EDIT.preview}>{preview ?? 'Choisissez une valeur pour voir l’aperçu.'}</p>
    {#if message}<p class="error" role="alert">{message}</p>{/if}
    {#if failures.length}
      <div class="failures" role="alert" data-testid={BATCH_EDIT.results}>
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
    <Button variant="primary" loading={busy} disabled={!parsed || !!parsed.error} onclick={apply} testid={BATCH_EDIT.apply}>Appliquer</Button>
  {/snippet}
</Dialog>

<style>
  .form {
    display: flex;
    flex-direction: column;
    gap: var(--space-4);
  }
  .preview {
    margin: 0;
    padding: var(--space-2) var(--space-3);
    background: var(--surface-muted);
    border-radius: 4px;
    font-size: var(--text-sm);
  }
  .error,
  .failures {
    margin: 0;
    color: var(--danger);
    font-size: var(--text-sm);
  }
  .failures ul {
    margin: var(--space-1) 0 0;
    padding-left: var(--space-4);
  }
</style>
