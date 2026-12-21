<script lang="ts">
  import Trash2Icon from '@lucide/svelte/icons/trash-2';
  import { prefs } from '../../app/prefs.svelte';
  import ConflictDialog from '../../lib/table/ConflictDialog.svelte';
  import DataTable from '../../lib/table/DataTable.svelte';
  import IconButton from '../../lib/ui/IconButton.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { createRecord, deleteRecord, newId, rememberUndo, restoreRecord } from './edit';
  import { createInlineEditor } from './inline.svelte';
  import { sortedVisits } from './lifecycle';
  import { TID } from './testids';
  import { tableHeight, visitColumns } from './subtables';
  import type { NestVisit } from './types';

  let { nestId, visits, canEdit, onchanged }: { nestId: string; visits: NestVisit[]; canEdit: boolean; onchanged: () => Promise<void> | void } = $props();

  const columns = $derived(visitColumns(canEdit));
  const visible = $derived(columns.filter((c) => canEdit || c.key !== 'actions').map((c) => c.key));
  const rows = $derived(sortedVisits(visits));

  const editor = createInlineEditor<NestVisit>({
    type: 'nest_visit',
    refresh: () => onchanged(),
    apply: () => void onchanged(),
  });

  const today = () => new Date().toISOString().slice(0, 10);
  let date = $state(today());
  let time = $state('');
  let eggs = $state('');
  let chicks = $state('');
  let notes = $state('');
  let busy = $state(false);
  let error = $state<string | null>(null);
  let dateInput = $state<HTMLInputElement>();

  function toInt(v: string): number | null {
    return v.trim() === '' ? null : Number(v);
  }

  async function add() {
    if (busy || !date) {
      error = 'La date est obligatoire.';
      return;
    }
    const e = toInt(eggs);
    const c = toInt(chicks);
    if ((e !== null && (!Number.isInteger(e) || e < 0)) || (c !== null && (!Number.isInteger(c) || c < 0))) {
      error = 'Les effectifs sont des entiers positifs.';
      return;
    }
    busy = true;
    error = null;
    const id = newId();
    const now = new Date().toISOString();
    const visitedAt = new Date(`${date}T${time || '12:00'}`).toISOString();
    const outcome = await createRecord('nest_visit', id, {
      id,
      nest_id: nestId,
      visited_at: visitedAt,
      eggs_seen: e,
      chicks_seen: c,
      notes: notes.trim() || null,
      created_at: now,
      updated_at: now,
    });
    busy = false;
    if (!outcome.ok) {
      error = outcome.message ?? 'Visite refusée.';
      return;
    }
    eggs = chicks = notes = time = '';
    await onchanged();
    rememberUndo('Visite ajoutée.', async () => {
      await deleteRecord('nest_visit', id);
      await onchanged();
    });
    dateInput?.focus();
  }

  async function remove(v: NestVisit) {
    const outcome = await deleteRecord('nest_visit', v.id);
    if (!outcome.ok) {
      toast(outcome.message ?? 'Suppression impossible.', { tone: 'error' });
      return;
    }
    await onchanged();
    rememberUndo('Visite supprimée.', async () => {
      await restoreRecord('nest_visit', v.id);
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

<section class="block" data-testid={TID.visits}>
  <h3>Visites <span class="n tnum">{rows.length}</span></h3>
  <DataTable
    {rows}
    {columns}
    {visible}
    rowId={(r) => r.id}
    density={prefs.density}
    label="Visites du nid"
    noun={['visite', 'visites']}
    toolbar={false}
    height={tableHeight(rows.length, prefs.density, canEdit)}
    oncommit={canEdit ? (c) => editor.commit(c) : undefined}
    testids={{
      root: TID.visits + '.grid',
      row: (_id, index) => TID.visitsRow(index),
      cell: (id, _index, key) => TID.visitsCell(id, key),
    }}
  >
    {#snippet cell(row, col)}
      {#if col.key === 'actions' && canEdit}
        <IconButton icon={Trash2Icon} label="Supprimer la visite" size="sm" onclick={() => void remove(row)} />
      {/if}
    {/snippet}
    {#snippet empty()}
      <p class="none">Aucune visite enregistrée.</p>
    {/snippet}
    {#snippet footer({ template })}
      {#if canEdit}
        <div class="add" style:grid-template-columns={template} data-testid={TID.visitsNew}>
          <div class="when">
            <input bind:this={dateInput} type="date" aria-label="Date de la visite" bind:value={date} onkeydown={onenter} data-testid={TID.visitsField('date')} />
            <input type="time" aria-label="Heure de la visite" bind:value={time} onkeydown={onenter} data-testid={TID.visitsField('time')} />
          </div>
          <input class="num" type="text" inputmode="numeric" placeholder="Œufs" aria-label="Œufs vus" bind:value={eggs} onkeydown={onenter} data-testid={TID.visitsField('eggs_seen')} />
          <input class="num" type="text" inputmode="numeric" placeholder="Poussins" aria-label="Poussins vus" bind:value={chicks} onkeydown={onenter} data-testid={TID.visitsField('chicks_seen')} />
          <input type="text" maxlength="2000" placeholder="Notes (Entrée pour ajouter)" aria-label="Notes de la visite" bind:value={notes} onkeydown={onenter} data-testid={TID.visitsField('notes')} />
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
    gap: 0;
    border-top: 1px solid var(--border);
    background: var(--surface-muted);
  }
  .add > * {
    min-width: 0;
  }
  .when {
    display: flex;
    gap: var(--space-1);
    padding: 0 var(--space-1);
  }
  input {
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
  .when input {
    margin: var(--space-1) 0;
    flex: 1;
  }
  .num {
    text-align: right;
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
