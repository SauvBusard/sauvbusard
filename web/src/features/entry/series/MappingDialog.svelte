<script lang="ts">
  import Button from '../../../lib/ui/Button.svelte';
  import Checkbox from '../../../lib/ui/Checkbox.svelte';
  import Dialog from '../../../lib/ui/Dialog.svelte';
  import Select from '../../../lib/ui/Select.svelte';
  import { TID } from '../testids';
  import { FIELDS, FIELD_LABEL, withHeaderFlag, type FieldKey, type ImportPlan } from './series';

  let {
    open = $bindable(false),
    table,
    plan,
    onapply,
  }: {
    open?: boolean;
    table: string[][];
    plan: ImportPlan | null;
    onapply: (plan: ImportPlan) => void;
  } = $props();

  let columns = $state<string[]>([]);
  let hasHeader = $state(false);

  $effect(() => {
    if (open && plan) {
      columns = plan.columns.map((c) => c ?? '');
      hasHeader = plan.hasHeader;
    }
  });

  const current = $derived(plan ? withHeaderFlag(plan, table, hasHeader) : null);
  const sample = $derived((col: number) => (current?.data ?? []).slice(0, 3).map((r) => r[col] ?? ''));
  const headerFor = (col: number) => (hasHeader ? (table[0]?.[col] ?? '') : `Colonne ${col + 1}`);
  const options = [{ value: '', label: 'Ignorer cette colonne' }, ...FIELDS.map((f) => ({ value: f, label: FIELD_LABEL[f] }))];
  const duplicate = $derived(
    (() => {
      const seen = new Set<string>();
      for (const c of columns) {
        if (!c) continue;
        if (seen.has(c)) return FIELD_LABEL[c as FieldKey];
        seen.add(c);
      }
      return null;
    })(),
  );

  function apply() {
    if (!current || duplicate) return;
    onapply({ ...current, columns: columns.map((c) => (c || null) as FieldKey | null), complete: true });
    open = false;
  }

</script>

<Dialog bind:open title="Associer les colonnes" description="Indiquez à quel champ correspond chaque colonne collée." width={720} testid={TID.series.mapping}>
  {#if current}
    <div class="body">
      <Checkbox bind:checked={hasHeader} label="La première ligne contient les en-têtes" />
      <table>
        <thead>
          <tr><th scope="col">Colonne collée</th><th scope="col">Aperçu</th><th scope="col">Champ</th></tr>
        </thead>
        <tbody>
          {#each columns as _, i (i)}
            <tr>
              <th scope="row">{headerFor(i) || `Colonne ${i + 1}`}</th>
              <td class="sample">{#each sample(i) as s, k (k)}<span>{s || '—'}</span>{/each}</td>
              <td>
                <Select label="Champ de la colonne {i + 1}" hideLabel bind:value={columns[i]} {options} testid={TID.series.mappingColumn(i)} />
              </td>
            </tr>
          {/each}
        </tbody>
      </table>
      {#if duplicate}<p class="warn" role="alert">« {duplicate} » est associé à plusieurs colonnes.</p>{/if}
    </div>
  {/if}
  {#snippet footer()}
    <Button variant="secondary" onclick={() => (open = false)}>Annuler</Button>
    <Button variant="primary" disabled={!!duplicate || !columns.some(Boolean)} onclick={apply} testid={TID.series.mappingApply}>Importer {current?.data.length ?? 0} lignes</Button>
  {/snippet}
</Dialog>

<style>
  .body {
    display: grid;
    gap: var(--space-3);
    max-height: 60vh;
    overflow: auto;
  }
  table {
    width: 100%;
    border-collapse: collapse;
    font: var(--text-sm);
  }
  th,
  td {
    padding: var(--space-1) var(--space-2);
    border-bottom: 1px solid var(--border);
    text-align: left;
    vertical-align: middle;
  }
  thead th {
    color: var(--text-muted);
    font-weight: 600;
  }
  tbody th {
    font-weight: 600;
    max-width: 160px;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .sample {
    display: grid;
    max-width: 260px;
    color: var(--text-muted);
    font: var(--text-xs);
  }
  .sample span {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .warn {
    margin: 0;
    color: var(--danger);
    font: var(--text-sm);
  }
</style>
