<script lang="ts">
  import { toCsv, type Cell } from '../../../lib/export/csv';
  import { downloadText } from '../../../lib/export/download';

  interface Props {
    title: string;
    columns: string[];
    rows: Cell[][];
    testid: string;
    filename: string;
    note?: string;
  }

  let { title, columns, rows, testid, filename, note }: Props = $props();

  function fmt(cell: Cell): string {
    if (cell === null) return '';
    if (typeof cell === 'number') return Number.isInteger(cell) ? String(cell) : String(Math.round(cell * 1000) / 1000);
    return String(cell);
  }
</script>

<section class="card" aria-label={title}>
  <div class="head">
    <h2>{title}</h2>
    <button type="button" data-testid={`${testid}.export_csv`} onclick={() => downloadText(toCsv(columns, rows), `${filename}.csv`)}>
      Exporter CSV
    </button>
  </div>
  {#if note}<p class="muted">{note}</p>{/if}
  <div class="scroll">
    <table class="data" data-testid={testid}>
      <thead><tr>{#each columns as c (c)}<th>{c}</th>{/each}</tr></thead>
      <tbody>
        {#each rows as row, i (i)}
          <tr>{#each row as cell, j (j)}<td class={typeof cell === 'number' ? 'num' : ''}>{fmt(cell)}</td>{/each}</tr>
        {:else}
          <tr><td colspan={columns.length} class="muted">Aucune donnée pour ces filtres.</td></tr>
        {/each}
      </tbody>
    </table>
  </div>
</section>

<style>
  .head {
    display: flex;
    justify-content: space-between;
    align-items: center;
    gap: 1rem;
  }
</style>
