<script lang="ts" module>
  export type TableCell = string | number | boolean | null;
</script>

<script lang="ts">
  import type { Snippet } from 'svelte';
  import { formatInt, formatNumber } from '../../../lib/ui/format';

  let {
    columns,
    rows,
    testid,
    caption,
    cell,
    onrow,
    selectedRow = null,
    empty = 'Aucune donnée pour ces filtres.',
    maxHeight,
    stacked = false,
  }: {
    columns: string[];
    rows: TableCell[][];
    testid?: string;
    caption?: string;
    cell?: Snippet<[TableCell, number, number]>;
    onrow?: (index: number) => void;
    selectedRow?: number | null;
    empty?: string;
    maxHeight?: string;
    stacked?: boolean;
  } = $props();

  function format(value: TableCell): string {
    if (value === null || value === '') return '–';
    if (typeof value === 'number') return Number.isInteger(value) ? formatInt(value) : formatNumber(value, 3);
    if (typeof value === 'boolean') return value ? 'oui' : 'non';
    return value;
  }

  const numeric = $derived(columns.map((_, c) => rows.length > 0 && rows.every((r) => r[c] === null || typeof r[c] === 'number')));
</script>

<div class="scroll" style:max-height={maxHeight} tabindex="-1">
  <table data-testid={testid} class={{ stacked }}>
    {#if caption}<caption class="sr-only">{caption}</caption>{/if}
    <thead>
      <tr>{#each columns as c, i (i)}<th scope="col" class={{ num: numeric[i] }}>{c}</th>{/each}</tr>
    </thead>
    <tbody>
      {#each rows as row, r (r)}
        <tr class={{ clickable: !!onrow, selected: selectedRow === r }} onclick={onrow ? () => onrow(r) : undefined}>
          {#each row as value, c (c)}
            <td class={{ num: numeric[c], muted: value === null }}>
              {#if cell}{@render cell(value, r, c)}{:else}{format(value)}{/if}
            </td>
          {/each}
        </tr>
      {:else}
        <tr><td colspan={columns.length} class="empty">{empty}</td></tr>
      {/each}
    </tbody>
  </table>
</div>

<style>
  .scroll {
    overflow: auto;
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    background:
      linear-gradient(to right, var(--surface), var(--surface)) left center / 24px 100% no-repeat local,
      linear-gradient(to left, var(--surface), var(--surface)) right center / 24px 100% no-repeat local,
      radial-gradient(farthest-side at 0 50%, color-mix(in srgb, var(--text) 28%, transparent), transparent) left center / 12px 100% no-repeat scroll,
      radial-gradient(farthest-side at 100% 50%, color-mix(in srgb, var(--text) 28%, transparent), transparent) right center / 12px 100% no-repeat scroll;
  }
  table {
    width: 100%;
    border-collapse: separate;
    border-spacing: 0;
    font-size: var(--row-font);
  }
  th,
  td {
    height: var(--row-h);
    padding: 0 var(--row-pad);
    border-bottom: 1px solid var(--border);
    text-align: left;
    white-space: nowrap;
    font-variant-numeric: tabular-nums;
  }
  th {
    position: sticky;
    top: 0;
    z-index: 1;
    height: var(--head-h);
    background: var(--surface-muted);
    color: var(--text-muted);
    font-weight: 600;
    white-space: normal;
    vertical-align: bottom;
    line-height: 1.25;
    padding-block: var(--space-1);
  }
  .num {
    text-align: right;
  }
  .stacked td {
    height: auto;
    padding-block: var(--space-1);
    vertical-align: middle;
    white-space: normal;
  }
  .stacked td.num {
    text-align: left;
  }
  .stacked th.num {
    text-align: left;
  }
  tbody tr:last-child td {
    border-bottom: 0;
  }
  tbody tr:hover {
    background: var(--surface-muted);
  }
  .selected {
    background: var(--surface-selected);
  }
  .clickable {
    cursor: pointer;
  }
  .muted {
    color: var(--text-muted);
  }
  .empty {
    text-align: center;
    color: var(--text-muted);
    height: 64px;
  }
</style>
