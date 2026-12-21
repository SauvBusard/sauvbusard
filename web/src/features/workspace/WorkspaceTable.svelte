<script lang="ts">
  import ArrowDownIcon from '@lucide/svelte/icons/arrow-down';
  import ArrowUpIcon from '@lucide/svelte/icons/arrow-up';
  import ImageIcon from '@lucide/svelte/icons/image';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { NestMark } from '../../lib/map';
  import { SPECIES_NAMES } from '../../lib/map/labels';
  import SpeciesDot from '../../lib/ui/SpeciesDot.svelte';
  import { formatInt } from '../../lib/ui/format';
  import type { Column, SortKey } from './columns';
  import type { WsRow } from './model';

  let {
    rows,
    columns,
    sort,
    selected,
    cursorKey = null,
    hoverKey = null,
    rowHeight,
    scrollTo = null,
    loading = false,
    label,
    onsort,
    onrow,
    oncheck,
    oncheckall,
    onhover,
  }: {
    rows: WsRow[];
    columns: Column[];
    sort: SortKey[];
    selected: ReadonlySet<string>;
    cursorKey?: string | null;
    hoverKey?: string | null;
    rowHeight: number;
    scrollTo?: { key: string; n: number } | null;
    loading?: boolean;
    label: string;
    onsort: (id: string, additive: boolean) => void;
    onrow: (row: WsRow, ctrl: boolean) => void;
    oncheck: (row: WsRow, shift: boolean) => void;
    oncheckall: (checked: boolean) => void;
    onhover: (key: string | null, source: 'table') => void;
  } = $props();

  const HEAD = 32;
  const MARGIN = 10;
  let viewport = $state<HTMLDivElement>();
  let top = $state(0);
  let height = $state(400);
  let lastScroll = -1;

  const start = $derived(Math.max(0, Math.floor(top / rowHeight) - MARGIN));
  const end = $derived(Math.min(rows.length, Math.ceil((top + height) / rowHeight) + MARGIN));
  const slice = $derived(rows.slice(start, end));
  const template = $derived(`36px ${columns.map((c) => (c.flex ? `minmax(${c.width}px, 1fr)` : `${c.width}px`)).join(' ')}`);
  const allChecked = $derived(rows.length > 0 && rows.every((r) => selected.has(r.key)));
  const someChecked = $derived(!allChecked && rows.some((r) => selected.has(r.key)));
  const ariaSort = (id: string) => {
    const k = sort.find((s) => s.id === id);
    return k ? (k.desc ? 'descending' : 'ascending') : 'none';
  };

  $effect(() => {
    const el = viewport;
    if (!el) return;
    const ro = new ResizeObserver(() => (height = el.clientHeight - HEAD));
    ro.observe(el);
    return () => ro.disconnect();
  });

  $effect(() => {
    const request = scrollTo;
    const el = viewport;
    if (!request || !el || request.n === lastScroll) return;
    lastScroll = request.n;
    const index = rows.findIndex((r) => r.key === request.key);
    if (index < 0) return;
    const rowTop = index * rowHeight;
    const visibleTop = el.scrollTop;
    const visibleBottom = visibleTop + el.clientHeight - HEAD;
    if (rowTop < visibleTop) el.scrollTop = rowTop;
    else if (rowTop + rowHeight > visibleBottom) el.scrollTop = rowTop + rowHeight - (el.clientHeight - HEAD);
  });

  function onscroll() {
    if (viewport) top = viewport.scrollTop;
  }

  function onclick(e: MouseEvent, row: WsRow) {
    if ((e.target as HTMLElement).closest('input, button, a')) return;
    onrow(row, e.ctrlKey || e.metaKey);
  }
</script>

<div
  class="grid"
  bind:this={viewport}
  {onscroll}
  role="grid"
  aria-label={label}
  aria-rowcount={rows.length + 1}
  aria-colcount={columns.length + 1}
  aria-multiselectable="true"
  data-testid="grid"
  data-row-count={rows.length}
  style:--cols={template}
  style:--row-h="{rowHeight}px"
>
  <div class="head" role="row" aria-rowindex="1">
    <div class="cell check" role="columnheader">
      <input
        type="checkbox"
        aria-label="Tout sélectionner"
        checked={allChecked}
        indeterminate={someChecked}
        onchange={(e) => oncheckall(e.currentTarget.checked)}
      />
    </div>
    {#each columns as c (c.id)}
      <div class={['cell', 'th', { end: c.align === 'end' }]} role="columnheader" aria-sort={ariaSort(c.id)}>
        <button type="button" onclick={(e) => onsort(c.id, e.shiftKey)} data-testid={`grid.header.${c.id}`}>
          <span>{c.label}</span>
          {#if ariaSort(c.id) === 'descending'}<ArrowDownIcon size={12} aria-hidden="true" />{:else if ariaSort(c.id) === 'ascending'}<ArrowUpIcon size={12} aria-hidden="true" />{/if}
        </button>
      </div>
    {/each}
  </div>

  {#if loading && rows.length === 0}
    <div class="skeleton" role="status"><Skeleton variant="rows" rows={10} /></div>
  {:else}
    <div class="body" style:height="{rows.length * rowHeight}px">
      <div class="window" style:transform="translateY({start * rowHeight}px)">
        {#each slice as row, i (row.key)}
          <!-- svelte-ignore a11y_click_events_have_key_events -->
          <div
            class={['row', { sel: selected.has(row.key), hover: hoverKey === row.key, cursor: cursorKey === row.key }]}
            role="row"
            tabindex="-1"
            aria-rowindex={start + i + 2}
            aria-selected={selected.has(row.key)}
            data-testid={`grid.row.${row.id}`}
            data-key={row.key}
            onclick={(e) => onclick(e, row)}
            onmouseenter={() => onhover(row.key, 'table')}
            onmouseleave={() => onhover(null, 'table')}
          >
            <div class="cell check" role="gridcell">
              <input
                type="checkbox"
                checked={selected.has(row.key)}
                aria-label={`Sélectionner la ligne ${start + i + 1}`}
                onclick={(e) => oncheck(row, e.shiftKey)}
                data-testid={`grid.check.${row.id}`}
              />
            </div>
            {#each columns as c (c.id)}
              <div class={['cell', { end: c.align === 'end', mono: c.mono }]} role="gridcell" data-testid={`grid.cell.${row.id}.${c.id}`}>
                {#if c.id === 'species'}
                  <SpeciesDot code={row.species} label={SPECIES_NAMES[row.species]} />
                {:else if c.id === 'status'}
                  <span class="status"><NestMark status={row.status ?? 'suspected'} />{c.text(row)}</span>
                {:else if c.id === 'media' && row.media}
                  <span class="media"><ImageIcon size={12} aria-hidden="true" />{row.media}</span>
                {:else}
                  <span class="txt" title={c.text(row).length > 18 ? c.text(row) : undefined}>{c.text(row)}</span>
                {/if}
              </div>
            {/each}
          </div>
        {/each}
      </div>
    </div>
  {/if}
</div>
<span class="sr-only" data-testid="grid.rowcount" aria-live="polite">{formatInt(rows.length)} lignes</span>

<style>
  .grid {
    position: relative;
    height: 100%;
    overflow: auto;
    font: var(--text-sm);
    font-size: 13px;
    background: var(--surface);
    min-width: 0;
  }
  :global([data-density='compact']) .grid {
    font-size: 12px;
  }
  :global([data-density='comfortable']) .grid {
    font-size: 14px;
  }
  .head,
  .row {
    display: grid;
    grid-template-columns: var(--cols);
    align-items: center;
    min-width: max-content;
  }
  .head {
    position: sticky;
    top: 0;
    z-index: 2;
    height: 32px;
    border-bottom: 1px solid var(--border);
    background: var(--surface-muted);
    color: var(--text-muted);
    font-weight: 600;
    font-size: 12px;
  }
  .row {
    height: var(--row-h);
    border-bottom: 1px solid var(--border);
    cursor: default;
  }
  .row.hover {
    background: var(--hover);
  }
  .row.sel {
    background: var(--surface-selected);
  }
  .row.cursor {
    box-shadow: inset 2px 0 0 var(--primary);
  }
  .row:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: -2px;
  }
  .cell {
    display: flex;
    align-items: center;
    min-width: 0;
    height: 100%;
    padding: 0 var(--space-2);
    overflow: hidden;
  }
  .cell.end {
    justify-content: flex-end;
    font-variant-numeric: tabular-nums;
  }
  .cell.mono {
    font-family: var(--font-mono);
    font-size: 0.92em;
  }
  .check {
    justify-content: center;
    padding: 0;
  }
  .check input {
    width: 16px;
    height: 16px;
    margin: 0;
    accent-color: var(--primary-fill);
    cursor: pointer;
  }
  .txt {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .th button {
    display: inline-flex;
    align-items: center;
    gap: 4px;
    height: 100%;
    max-width: 100%;
    padding: 0;
    border: 0;
    background: transparent;
    color: inherit;
    font: inherit;
    cursor: pointer;
  }
  .th button:hover {
    color: var(--text);
  }
  .th button:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 2px;
  }
  .th.end button {
    flex-direction: row-reverse;
  }
  .status {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    min-width: 0;
    white-space: nowrap;
  }
  .media {
    display: inline-flex;
    align-items: center;
    gap: 3px;
    color: var(--text-muted);
  }
  .body {
    position: relative;
    min-width: max-content;
  }
  .window {
    position: absolute;
    inset: 0 0 auto 0;
    will-change: transform;
  }
  .skeleton {
    padding: var(--space-3);
  }
</style>
