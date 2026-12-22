<script lang="ts">
  import ArrowDownIcon from '@lucide/svelte/icons/arrow-down';
  import ArrowUpIcon from '@lucide/svelte/icons/arrow-up';
  import { onMount } from 'svelte';
  import type { Cell } from '../../lib/export/csv';
  import { columnWidths, formatCell, nextSort, sortOrder, type Sort } from './sort';

  let { columns, rows, testid }: { columns: string[]; rows: Cell[][]; testid?: string } = $props();

  const MAX_DOM_ROWS = 80;
  let el: HTMLDivElement | undefined = $state();
  let viewport = $state(400);
  let scrollTop = $state(0);
  let rowH = $state(32);
  let sort = $state<Sort | null>(null);

  const headH = $derived(rowH + 4);
  const widths = $derived(columnWidths(columns, rows));
  const total = $derived(widths.reduce((a, b) => a + b, 0));
  const template = $derived(widths.map((w, i) => (i === widths.length - 1 ? `minmax(${w}px, 1fr)` : `${w}px`)).join(' '));
  const order = $derived(sortOrder(rows, sort));
  const numeric = $derived(columns.map((_, i) => rows.slice(0, 50).every((r) => r[i] === null || typeof r[i] === 'number')));
  const start = $derived(Math.max(0, Math.floor(scrollTop / rowH) - 4));
  const count = $derived(Math.min(MAX_DOM_ROWS, Math.ceil(viewport / rowH) + 8, rows.length - start));
  const visible = $derived(Array.from({ length: Math.max(0, count) }, (_, i) => start + i));

  onMount(() => {
    if (!el) return;
    const h = parseFloat(getComputedStyle(el).getPropertyValue('--row-h'));
    if (h > 0) rowH = h;
  });

  $effect(() => {
    void columns;
    void rows;
    sort = null;
    if (el) el.scrollTop = 0;
  });

  function ariaSort(i: number): 'ascending' | 'descending' | 'none' {
    if (sort?.col !== i) return 'none';
    return sort.dir === 'asc' ? 'ascending' : 'descending';
  }
</script>

<div
  class="scroll"
  bind:this={el}
  bind:clientHeight={viewport}
  onscroll={(e) => (scrollTop = e.currentTarget.scrollTop)}
  role="grid"
  tabindex="0"
  aria-label="Résultat de la requête"
  aria-rowcount={rows.length + 1}
  aria-colcount={columns.length}
  data-testid={testid}
  data-dom-rows={visible.length}
>
  <div class="inner" style:min-width="{total}px" style:height="{headH + rows.length * rowH}px">
    <div class="head" role="row" style:grid-template-columns={template} style:height="{headH}px">
      {#each columns as column, i (i)}
        <button type="button" role="columnheader" aria-sort={ariaSort(i)} class={{ num: numeric[i] }} onclick={() => (sort = nextSort(sort, i))} title={column}>
          <span class="label">{column}</span>
          {#if sort?.col === i}
            {#if sort.dir === 'asc'}<ArrowUpIcon size={14} aria-hidden="true" />{:else}<ArrowDownIcon size={14} aria-hidden="true" />{/if}
          {/if}
        </button>
      {/each}
    </div>
    <div class="body" style:transform="translateY({headH + start * rowH}px)">
      {#each visible as index (index)}
        {const row = $derived(rows[order[index]!]!)}
        <div class="row" role="row" aria-rowindex={index + 2} style:grid-template-columns={template} style:height="{rowH}px">
          {#each columns as _, c (c)}
            {const text = $derived(formatCell(row[c] ?? null))}
            <span role="gridcell" class={{ num: numeric[c], null: row[c] === null }} title={text.length > 30 ? text : undefined}>{text}</span>
          {/each}
        </div>
      {/each}
    </div>
  </div>
</div>

<style>
  .scroll {
    height: 100%;
    min-height: 120px;
    overflow: auto;
    background: var(--surface);
    font-size: var(--row-font);
  }
  .inner {
    position: relative;
    width: 100%;
  }
  .head {
    position: sticky;
    top: 0;
    z-index: 1;
    display: grid;
    background: var(--surface-muted);
    border-bottom: 1px solid var(--border);
  }
  .head button {
    display: flex;
    align-items: center;
    gap: var(--space-1);
    min-width: 0;
    padding: 0 var(--row-pad);
    border: 0;
    border-right: 1px solid var(--border);
    background: transparent;
    font: var(--text-sm);
    font-weight: 600;
    text-align: left;
    color: var(--text);
  }
  .head button:hover {
    background: var(--hover);
  }
  .head button.num {
    justify-content: flex-end;
  }
  .label {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .body {
    position: absolute;
    top: 0;
    left: 0;
    width: 100%;
    min-width: 100%;
  }
  .row {
    display: grid;
    align-items: center;
    border-bottom: 1px solid var(--border);
  }
  .row:hover {
    background: var(--surface-muted);
  }
  .row span {
    overflow: hidden;
    padding: 0 var(--row-pad);
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .row .num {
    text-align: right;
    font-variant-numeric: tabular-nums;
  }
</style>
