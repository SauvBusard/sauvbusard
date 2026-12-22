<script lang="ts">
  import CircleCheckIcon from '@lucide/svelte/icons/circle-check';
  import CircleXIcon from '@lucide/svelte/icons/circle-x';
  import XIcon from '@lucide/svelte/icons/x';
  import { TID } from '../testids';
  import { FIELDS, FIELD_LABEL, isBlank, type FieldKey, type SeriesRef, type SeriesRow, type Validation } from './series';

  let {
    rows = $bindable(),
    validations,
    reference,
    onremove,
    onadd,
  }: {
    rows: SeriesRow[];
    validations: Validation[];
    reference: SeriesRef;
    onremove: (index: number) => void;
    onadd: () => void;
  } = $props();

  const id = $props.id();
  let table = $state<HTMLTableElement>();

  const LISTS: Partial<Record<FieldKey, string[]>> = $derived({
    species: reference.species.map((s) => s.label_fr),
    sex: reference.sexes.map((s) => s.label_fr),
    tag_status: reference.tag_statuses.map((s) => s.label_fr),
    breeding_index: ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'],
  });

  const PLACEHOLDER: Partial<Record<FieldKey, string>> = { date: 'jj/mm/aaaa', time: 'hh:mm', lat: '48.68000', lon: '5.89000' };
  const WIDTH: Record<FieldKey, string> = {
    date: '96px',
    time: '60px',
    lat: '84px',
    lon: '84px',
    species: '156px',
    sex: '88px',
    breeding_index: '56px',
    tag_status: '88px',
    wing_tag_code: '64px',
    count: '64px',
    notes: 'auto',
  };

  const states = $derived(
    rows.map((row, i) => {
      const v = validations[i];
      const blank = isBlank(row);
      const bad = !blank && (!v?.record || Object.values(row.serverErrors).some(Boolean) || !!row.rowError);
      const errors = Object.keys(v?.errors ?? {}).length + Object.values(row.serverErrors).filter(Boolean).length + (row.rowError ? 1 : 0);
      return { blank, bad, errors, state: blank ? 'blank' : bad ? 'error' : 'ok' };
    }),
  );

  function cellMessage(i: number, field: FieldKey): string | null {
    return rows[i]!.serverErrors[field] ?? validations[i]?.errors[field] ?? null;
  }

  function focusCell(row: number, field: FieldKey) {
    table?.querySelector<HTMLInputElement>(`[data-row="${row}"][data-field="${field}"]`)?.focus();
  }

  function keydown(event: KeyboardEvent, i: number, field: FieldKey) {
    const input = event.currentTarget as HTMLInputElement;
    const col = FIELDS.indexOf(field);
    if (event.key === 'Enter') {
      event.preventDefault();
      if (i === rows.length - 1) {
        onadd();
        queueMicrotask(() => focusCell(i + 1, field));
      } else focusCell(i + 1, field);
    } else if (event.key === 'ArrowDown' && !event.altKey) {
      event.preventDefault();
      focusCell(i + 1, field);
    } else if (event.key === 'ArrowUp' && !event.altKey) {
      event.preventDefault();
      focusCell(i - 1, field);
    } else if (event.key === 'ArrowRight' && input.selectionStart === input.value.length && input.selectionEnd === input.value.length && col < FIELDS.length - 1) {
      event.preventDefault();
      focusCell(i, FIELDS[col + 1]!);
    } else if (event.key === 'ArrowLeft' && input.selectionStart === 0 && input.selectionEnd === 0 && col > 0) {
      event.preventDefault();
      focusCell(i, FIELDS[col - 1]!);
    }
  }

  function input(i: number, field: FieldKey, value: string) {
    rows[i]!.cells[field] = value;
    rows[i]!.serverErrors[field] = undefined;
    rows[i]!.rowError = null;
  }

  export function focusFirst(index: number) {
    focusCell(index, 'date');
  }
</script>

{#each Object.entries(LISTS) as [field, values] (field)}
  <datalist id="{id}-{field}">
    {#each values as v (v)}<option value={v}></option>{/each}
  </datalist>
{/each}

<div class="wrap">
  <table bind:this={table} role="grid" aria-label="Observations à enregistrer" aria-rowcount={rows.length + 1} data-testid={TID.series.grid}>
    <thead>
      <tr>
        <th class="num" scope="col">#</th>
        {#each FIELDS as field (field)}
          <th scope="col" style:width={WIDTH[field]}>{FIELD_LABEL[field]}</th>
        {/each}
        <th class="state" scope="col">État</th>
      </tr>
    </thead>
    <tbody>
      {#each rows as row, i (row.id)}
        <tr data-testid={TID.series.row(i)} class={{ bad: states[i]?.bad }}>
          <td class="num">{i + 1}</td>
          {#each FIELDS as field (field)}
            <td class={{ err: !!cellMessage(i, field) }}>
              <input
                type="text"
                value={row.cells[field]}
                oninput={(e) => input(i, field, e.currentTarget.value)}
                onkeydown={(e) => keydown(e, i, field)}
                list={LISTS[field] ? `${id}-${field}` : undefined}
                inputmode={field === 'lat' || field === 'lon' ? 'decimal' : field === 'count' || field === 'breeding_index' ? 'numeric' : undefined}
                placeholder={PLACEHOLDER[field]}
                autocomplete="off"
                spellcheck="false"
                class={{ mono: field === 'date' || field === 'time' || field === 'lat' || field === 'lon', right: field === 'count' || field === 'breeding_index' }}
                aria-label="{FIELD_LABEL[field]}, ligne {i + 1}"
                aria-invalid={cellMessage(i, field) ? 'true' : undefined}
                title={cellMessage(i, field) ?? undefined}
                data-row={i}
                data-field={field}
                data-testid={TID.series.cell(i, field)}
              />
            </td>
          {/each}
          <td class="state">
            <span class="status" data-testid={TID.series.rowStatus(i)} data-state={states[i]?.state}>
              {#if states[i]?.blank}
                <span class="sr">Ligne vide</span>
              {:else if states[i]?.bad}
                <CircleXIcon size={16} aria-hidden="true" />
                <span class="count">{states[i]?.errors}</span>
                <span class="sr">en erreur</span>
              {:else}
                <CircleCheckIcon size={16} aria-hidden="true" />
                <span class="sr">valide</span>
              {/if}
            </span>
            <button type="button" class="rm" aria-label="Retirer la ligne {i + 1}" onclick={() => onremove(i)}><XIcon size={14} aria-hidden="true" /></button>
          </td>
        </tr>
        {#if row.rowError}
          <tr class="note"><td></td><td colspan={FIELDS.length + 1}>{row.rowError}</td></tr>
        {/if}
      {/each}
      <tr class="new" data-testid={TID.series.newRow}>
        <td class="num">{rows.length + 1}</td>
        <td colspan={FIELDS.length + 1}>
          <button
            type="button"
            onclick={() => {
              onadd();
              queueMicrotask(() => focusCell(rows.length - 1, 'date'));
            }}>─ nouvelle ligne ─</button
          >
        </td>
      </tr>
    </tbody>
  </table>
</div>

<style>
  .wrap {
    overflow: auto;
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
    max-height: calc(100dvh - 300px);
  }
  table {
    width: 100%;
    min-width: 1120px;
    border-collapse: separate;
    border-spacing: 0;
    table-layout: fixed;
    font: var(--text-sm);
  }
  th {
    position: sticky;
    top: 0;
    z-index: 1;
    height: 36px;
    padding: 0 var(--space-2);
    background: var(--surface-muted);
    border-bottom: 1px solid var(--border);
    color: var(--text-muted);
    font-weight: 600;
    text-align: left;
    white-space: nowrap;
  }
  td {
    height: 32px;
    padding: 0;
    border-bottom: 1px solid var(--border);
    border-right: 1px solid var(--border);
  }
  td:last-child,
  th:last-child {
    border-right: 0;
  }
  .num {
    width: 36px;
    padding: 0 var(--space-2);
    color: var(--text-muted);
    text-align: right;
    font-variant-numeric: tabular-nums;
  }
  .state {
    width: 80px;
    padding: 0 var(--space-2);
    white-space: nowrap;
  }
  td.state {
    display: table-cell;
  }
  td input {
    width: 100%;
    height: 31px;
    padding: 0 var(--space-2);
    border: 0;
    border-radius: 0;
    background: transparent;
    color: var(--text);
    font: inherit;
    outline: none;
    text-overflow: ellipsis;
  }
  td input:focus-visible {
    box-shadow: inset 0 0 0 2px var(--focus);
    background: var(--surface);
  }
  td input.mono {
    font-variant-numeric: tabular-nums;
  }
  td input.right {
    text-align: right;
  }
  td.err {
    background: var(--danger-surface);
  }
  td.err input {
    color: var(--danger);
  }
  tr:hover td:not(.err) {
    background: var(--surface-muted);
  }
  .status {
    display: inline-flex;
    align-items: center;
    gap: var(--space-1);
    vertical-align: middle;
    color: var(--primary);
  }
  .status[data-state='error'] {
    color: var(--danger);
  }
  .status[data-state='blank'] {
    color: var(--text-disabled);
  }
  .count {
    font-weight: 600;
    font-variant-numeric: tabular-nums;
  }
  .rm {
    margin-inline-start: var(--space-2);
    width: 24px;
    height: 24px;
    display: inline-grid;
    place-items: center;
    vertical-align: middle;
    border: 0;
    border-radius: var(--radius-control);
    background: transparent;
    color: var(--text-muted);
    cursor: pointer;
  }
  .rm:hover {
    background: var(--hover);
    color: var(--text);
  }
  .rm:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 1px;
  }
  .note td {
    height: auto;
    padding: var(--space-1) var(--space-2);
    background: var(--danger-surface);
    color: var(--danger);
    font: var(--text-xs);
  }
  .new td {
    border-right: 0;
  }
  .new button {
    width: 100%;
    height: 32px;
    padding: 0 var(--space-2);
    border: 0;
    background: transparent;
    color: var(--text-muted);
    text-align: left;
    cursor: pointer;
    font: inherit;
  }
  .new button:hover {
    background: var(--surface-muted);
    color: var(--text);
  }
  .new button:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: -2px;
  }
  .sr {
    position: absolute;
    width: 1px;
    height: 1px;
    overflow: hidden;
    clip-path: inset(50%);
    white-space: nowrap;
  }
</style>
