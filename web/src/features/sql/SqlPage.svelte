<script lang="ts">
  import { onMount } from 'svelte';
  import Chart from '../analysis/components/Chart.svelte';
  import { quickChart, type ChartKind } from '../../lib/opendata/charts';
  import { SQL_ROW_LIMIT } from '../../app/config';
  import { toCsv, type Cell } from '../../lib/export/csv';
  import { cancelQuery, queryLimited, readableError } from '../../lib/opendata/duckdb';
  import { downloadText } from '../../lib/export/download';
  import { SQL_EXAMPLES } from './examples';
  import { decodeQuery, encodeQuery } from '../../lib/export/share';
  import { TID } from './testids';

  const ROW_HEIGHT = 28;
  const VIEW_ROWS = 14;

  let sql = $state('');
  let running = $state(false);
  let error = $state('');
  let cancelled = $state(false);
  let columns = $state<string[]>([]);
  let rows = $state<Cell[][]>([]);
  let truncated = $state(false);
  let hasResult = $state(false);
  let elapsed = $state(0);
  let scrollTop = $state(0);
  let kind = $state<ChartKind>('bar');
  let xCol = $state('');
  let yCol = $state('');
  let token = 0;

  onMount(() => {
    const shared = decodeQuery(window.location.hash);
    if (shared !== null) sql = shared;
  });

  const shareHref = $derived(`${window.location.origin}${window.location.pathname}${encodeQuery(sql)}`);

  async function run() {
    if (running || !sql.trim()) return;
    const mine = ++token;
    running = true;
    cancelled = false;
    error = '';
    const started = performance.now();
    try {
      const res = await queryLimited(sql);
      if (mine !== token) return;
      columns = res.columns;
      rows = res.rows;
      truncated = res.truncated;
      hasResult = true;
      scrollTop = 0;
      elapsed = Math.round(performance.now() - started);
      xCol = columns[0] ?? '';
      const numeric = columns.find((c, i) => i > 0 && res.rows.slice(0, 50).every((r) => typeof r[i] === 'number' || r[i] === null));
      yCol = numeric ?? columns[1] ?? columns[0] ?? '';
    } catch (e) {
      if (mine !== token) return;
      if (cancelled) {
        error = 'Requête annulée.';
      } else {
        error = readableError(e);
      }
    } finally {
      if (mine === token) running = false;
    }
  }

  async function cancel() {
    cancelled = true;
    await cancelQuery().catch(() => undefined);
  }

  async function copyShare() {
    try {
      await navigator.clipboard.writeText(shareHref);
    } catch {
      return;
    }
  }

  const start = $derived(Math.max(0, Math.floor(scrollTop / ROW_HEIGHT) - 5));
  const end = $derived(Math.min(rows.length, start + VIEW_ROWS + 10));
  const visible = $derived(rows.slice(start, end));

  const chartRows = $derived(
    rows.slice(0, 2000).map((r) => Object.fromEntries(columns.map((c, i) => [c, r[i] ?? null]))),
  );
  const chartOptions = $derived(hasResult ? quickChart(chartRows, kind, xCol, yCol) : null);

  function fmt(cell: Cell): string {
    if (cell === null) return '';
    if (typeof cell === 'number' && !Number.isInteger(cell)) return String(Math.round(cell * 10000) / 10000);
    return String(cell);
  }
</script>

<h1>Atelier SQL</h1>
<p class="lead">
  Interrogez le snapshot avec DuckDB, directement dans votre navigateur. Tables : observations, nests, nest_visits, chicks, departements, species, codes.
</p>

<section class="card">
  <h2>Exemples</h2>
  <div class="row">
    {#each SQL_EXAMPLES as ex, i (i)}
      <button type="button" data-testid={TID.sql.example(i)} onclick={() => (sql = ex.sql)}>{ex.title}</button>
    {/each}
  </div>
</section>

<section class="card">
  <label class="field" for="sql-editor">Requête</label>
  <textarea
    id="sql-editor"
    rows="9"
    spellcheck="false"
    data-testid={TID.sql.editor}
    bind:value={sql}
    placeholder="SELECT * FROM observations LIMIT 10"
    onkeydown={(e) => {
      if ((e.ctrlKey || e.metaKey) && e.key === 'Enter') {
        e.preventDefault();
        void run();
      }
    }}
  ></textarea>
  <div class="row actions">
    <button class="primary" type="button" data-testid={TID.sql.run} disabled={running || !sql.trim()} onclick={run}>Exécuter</button>
    {#if running}
      <button type="button" data-testid={TID.sql.cancel} onclick={cancel}>Annuler</button>
      <span class="muted" role="status">Exécution en cours…</span>
    {/if}
    <a class="button" data-testid={TID.sql.share} href={shareHref} target="_blank" rel="noopener" onclick={copyShare}>Lien de partage</a>
  </div>
</section>

{#if error}
  <p class="error card" role="alert" data-testid={TID.sql.error}>{error}</p>
{/if}

{#if hasResult}
  <section class="card">
    <div class="head">
      <h2>Résultat</h2>
      <div class="row">
        <span class="badge" data-testid={TID.sql.rowcount}>{rows.length} ligne(s)</span>
        <span class="muted">{elapsed} ms</span>
        <button type="button" data-testid={TID.sql.exportCsv} onclick={() => downloadText(toCsv(columns, rows), 'sauvbusard-requete.csv')}>Exporter CSV</button>
      </div>
    </div>
    {#if truncated}
      <p class="muted" data-testid={TID.sql.truncated}>{SQL_ROW_LIMIT.toLocaleString('fr-FR')} premières lignes affichées.</p>
    {/if}
    <div class="viewport" style:height={`${(Math.min(rows.length, VIEW_ROWS) + 1) * ROW_HEIGHT + 4}px`} onscroll={(e) => (scrollTop = e.currentTarget.scrollTop)}>
      <table class="data" data-testid={TID.sql.resultTable}>
        <thead><tr>{#each columns as c (c)}<th>{c}</th>{/each}</tr></thead>
        <tbody>
          <tr style:height={`${start * ROW_HEIGHT}px`} aria-hidden="true"><td colspan={Math.max(1, columns.length)}></td></tr>
          {#each visible as row, i (start + i)}
            <tr style:height={`${ROW_HEIGHT}px`}>{#each row as cell, j (j)}<td class={typeof cell === 'number' ? 'num' : ''}>{fmt(cell)}</td>{/each}</tr>
          {/each}
          <tr style:height={`${(rows.length - end) * ROW_HEIGHT}px`} aria-hidden="true"><td colspan={Math.max(1, columns.length)}></td></tr>
        </tbody>
      </table>
    </div>
  </section>

  <div class="card row">
    <label class="field">Type de graphe
      <select data-testid={TID.sql.chartType} bind:value={kind}>
        <option value="bar">Barres</option>
        <option value="line">Lignes</option>
        <option value="dot">Points</option>
      </select>
    </label>
    <label class="field">Axe x
      <select data-testid={TID.sql.chartX} bind:value={xCol}>{#each columns as c (c)}<option value={c}>{c}</option>{/each}</select>
    </label>
    <label class="field">Axe y
      <select data-testid={TID.sql.chartY} bind:value={yCol}>{#each columns as c (c)}<option value={c}>{c}</option>{/each}</select>
    </label>
  </div>
  <Chart
    options={chartOptions}
    testid={TID.sql.chart}
    exportTestid={TID.sql.exportPng}
    title="Graphe rapide"
    filename="sauvbusard-requete"
    empty="Choisissez deux colonnes pour tracer un graphe."
  />
{/if}

<style>
  textarea {
    width: 100%;
    font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
    font-size: 0.9rem;
    margin-top: 0.25rem;
  }
  .actions {
    margin-top: 0.5rem;
    align-items: center;
  }
  .head {
    display: flex;
    justify-content: space-between;
    align-items: center;
    flex-wrap: wrap;
    gap: 0.5rem;
  }
  .viewport {
    overflow: auto;
    border: 1px solid var(--border);
    border-radius: 8px;
  }
  .viewport :global(td) {
    padding-top: 0;
    padding-bottom: 0;
  }
  a.button {
    text-decoration: none;
    display: inline-flex;
    align-items: center;
    color: var(--text);
  }
</style>
