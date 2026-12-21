<script lang="ts">
  import Trash2Icon from '@lucide/svelte/icons/trash-2';
  import { prefs } from '../../app/prefs.svelte';
  import ConflictDialog from '../../lib/table/ConflictDialog.svelte';
  import DataTable from '../../lib/table/DataTable.svelte';
  import { fullReference } from '../../lib/table/reference.svelte';
  import { formatDate } from '../../lib/ui/format';
  import IconButton from '../../lib/ui/IconButton.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { createRecord, deleteRecord, newId, rememberUndo, restoreRecord } from './edit';
  import { createInlineEditor } from './inline.svelte';
  import { chickAge, sortedChicks } from './lifecycle';
  import { chickColumns, tableHeight } from './subtables';
  import { TID } from './testids';
  import type { NestChick } from './types';

  let { nestId, species, chicks, canEdit, onchanged }: { nestId: string; species: string; chicks: NestChick[]; canEdit: boolean; onchanged: () => Promise<void> | void } = $props();

  const columns = $derived(chickColumns(canEdit));
  const visible = $derived(columns.filter((c) => canEdit || c.key !== 'actions').map((c) => c.key));
  const rows = $derived(sortedChicks(chicks));

  const editor = createInlineEditor<NestChick>({
    type: 'nest_chick',
    refresh: () => onchanged(),
    apply: () => void onchanged(),
  });

  const today = () => new Date().toISOString().slice(0, 10);
  let ring = $state('');
  let sex = $state('?');
  let weight = $state('');
  let wing = $state('');
  let ringedOn = $state(today());
  let busy = $state(false);
  let error = $state<string | null>(null);
  let ringInput = $state<HTMLInputElement>();

  const preview = $derived(chickAge(species, wing.trim() === '' ? null : Number(wing), ringedOn, fullReference.value?.wing_age_table ?? []));
  const sexes = $derived(fullReference.value?.chick_sexes ?? []);

  function toInt(v: string): number | null {
    return v.trim() === '' ? null : Number(v);
  }

  async function add() {
    if (busy) return;
    const w = toInt(weight);
    const a = toInt(wing);
    if ((w !== null && (!Number.isInteger(w) || w < 1)) || (a !== null && (!Number.isInteger(a) || a < 1))) {
      error = 'Poids et aile sont des entiers positifs.';
      return;
    }
    busy = true;
    error = null;
    const id = newId();
    const now = new Date().toISOString();
    const outcome = await createRecord('nest_chick', id, {
      id,
      nest_id: nestId,
      ring_number: ring.trim() || null,
      sex,
      weight_g: w,
      wing_mm: a,
      ringed_on: ringedOn || null,
      created_at: now,
      updated_at: now,
    });
    busy = false;
    if (!outcome.ok) {
      error = outcome.message ?? 'Poussin refusé.';
      return;
    }
    ring = weight = wing = '';
    await onchanged();
    rememberUndo('Poussin ajouté.', async () => {
      await deleteRecord('nest_chick', id);
      await onchanged();
    });
    ringInput?.focus();
  }

  async function remove(c: NestChick) {
    const outcome = await deleteRecord('nest_chick', c.id);
    if (!outcome.ok) {
      toast(outcome.message ?? 'Suppression impossible.', { tone: 'error' });
      return;
    }
    await onchanged();
    rememberUndo('Poussin supprimé.', async () => {
      await restoreRecord('nest_chick', c.id);
      await onchanged();
    });
  }

  function onenter(event: KeyboardEvent) {
    if (event.key === 'Enter') {
      event.preventDefault();
      void add();
    }
  }
</script>

<section class="block" data-testid={TID.chicks}>
  <h3>Poussins <span class="n tnum">{rows.length}</span></h3>
  <DataTable
    {rows}
    {columns}
    {visible}
    rowId={(r) => r.id}
    density={prefs.density}
    label="Poussins du nid"
    noun={['poussin', 'poussins']}
    toolbar={false}
    height={tableHeight(rows.length, prefs.density, canEdit)}
    oncommit={canEdit ? (c) => editor.commit(c) : undefined}
    testids={{
      root: TID.chicks + '.grid',
      row: (_id, index) => TID.chicksRow(index),
      cell: (id, _index, key) => TID.chicksCell(id, key),
    }}
  >
    {#snippet cell(row, col)}
      {#if col.key === 'actions' && canEdit}
        <IconButton icon={Trash2Icon} label="Supprimer le poussin" size="sm" onclick={() => void remove(row)} />
      {/if}
    {/snippet}
    {#snippet empty()}
      <p class="none">Aucun poussin enregistré.</p>
    {/snippet}
    {#snippet footer({ template })}
      {#if canEdit}
        <div class="add" style:grid-template-columns={template} data-testid={TID.chicksNew}>
          <input bind:this={ringInput} class="mono" type="text" maxlength="32" placeholder="Bague" aria-label="Numéro de bague" bind:value={ring} onkeydown={onenter} data-testid={TID.chicksField('ring_number')} />
          <select aria-label="Sexe" bind:value={sex} onkeydown={onenter} data-testid={TID.chicksField('sex')}>
            {#each sexes as s (s.code)}<option value={s.code}>{s.label_fr}</option>{/each}
          </select>
          <input class="num" type="text" inputmode="numeric" placeholder="g" aria-label="Poids en grammes" bind:value={weight} onkeydown={onenter} data-testid={TID.chicksField('weight_g')} />
          <input class="num" type="text" inputmode="numeric" placeholder="mm" aria-label="Aile pliée en millimètres" bind:value={wing} onkeydown={onenter} data-testid={TID.chicksField('wing_mm')} />
          <input type="date" aria-label="Date de baguage" bind:value={ringedOn} onkeydown={onenter} data-testid={TID.chicksField('ringed_on')} />
          <span class="preview tnum" role="status" aria-live="polite" data-testid={TID.chicksAgePreview}>{preview ? `${preview.age_days} jours` : ''}</span>
          <span class="preview tnum">{preview?.birth_on ? formatDate(preview.birth_on) : ''}</span>
          <span class="state" aria-live="polite">{busy ? '…' : ''}</span>
        </div>
        {#if error}<p class="err" role="alert">{error}</p>{/if}
      {/if}
    {/snippet}
  </DataTable>
</section>

{#if editor.conflict}
  {#key editor.conflict}
    <ConflictDialog open rows={editor.conflict.rows} who={editor.conflict.who} at={editor.conflict.at} onkeep={editor.conflict.keep} ontake={editor.conflict.take} />
  {/key}
{/if}

<style>
  .none {
    margin: 0;
    padding: var(--space-3);
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .block {
    display: grid;
    gap: var(--space-2);
  }
  h3 {
    font: var(--title-sm);
  }
  .n {
    margin-left: var(--space-1);
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .add {
    display: grid;
    align-items: center;
    border-top: 1px solid var(--border);
    background: var(--surface-muted);
  }
  .add > * {
    min-width: 0;
  }
  input,
  select {
    height: 26px;
    margin: var(--space-1);
    padding: 0 var(--space-2);
    border: 1px solid var(--control-border);
    border-radius: var(--radius-control);
    background: var(--surface);
    color: var(--text);
    font: var(--text-sm);
    min-width: 0;
  }
  .num {
    text-align: right;
  }
  .preview {
    padding: 0 var(--space-2);
    font: var(--text-sm);
    text-align: right;
    color: var(--primary);
  }
  .state {
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .err {
    padding: var(--space-1) var(--space-3);
    font: var(--text-xs);
    color: var(--danger);
  }
</style>
