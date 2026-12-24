<script lang="ts">
  import SearchIcon from '@lucide/svelte/icons/search';
  import Button from '../../lib/ui/Button.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import Badge from '../../lib/ui/Badge.svelte';
  import { toCsv, type Cell } from '../../lib/export/csv';
  import { exportNotice } from '../../lib/opendata/notice';
  import { downloadText } from '../../lib/export/download';
  import { exportFileName } from '../../lib/export/filename';
  import { query, readableError } from '../../lib/opendata/duckdb';
  import { liveQuery } from '../../lib/opendata/liveQuery.svelte';
  import { melanisticSql, sexRatioSql } from '../../lib/opendata/queries.misc';
  import { tagSearchSql } from '../../lib/opendata/queries';
  import { currentFilters, scope } from '../../lib/opendata/scope.svelte';
  import { subtitleOf } from '../../lib/opendata/scopeLabel';
  import { catalogRegions, codeLabel, departementLabel, snapshot } from '../../lib/opendata/snapshot.svelte';
  import { rateChartSpec, rateItems } from '../../lib/opendata/charts';
  import { formatDate, formatInt } from '../../lib/ui/format';
  import { TID } from './testids';
  import AnalysisPage from './components/AnalysisPage.svelte';
  import StatChart from './components/StatChart.svelte';
  import StatTable from './components/StatTable.svelte';

  let input = $state('');
  let searched = $state('');
  let rows = $state<Cell[][]>([]);
  let error = $state('');
  let busy = $state(false);

  const filters = $derived(currentFilters());
  const generated = $derived(snapshot.manifest?.generated_at ?? null);
  const cat = $derived(snapshot.catalog);

  const sex = liveQuery<{ species: string; year: number; k: number; n: number }>(() => sexRatioSql(filters));
  const byDepartement = $derived(catalogRegions(scope.outside).length <= 1);
  const mel = liveQuery<{ key: string; k: number; n: number }>(() => melanisticSql(filters, byDepartement ? 'departement_code' : 'region_code'));

  async function search(event: SubmitEvent) {
    event.preventDefault();
    const code = input.trim();
    if (!code) return;
    busy = true;
    error = '';
    try {
      const res = await query(tagSearchSql(code));
      rows = res.rows.map((r) => [r[0] === null ? null : formatDate(String(r[0])), r[1] ?? null, r[2] == null ? null : codeLabel('species', String(r[2])), r[3] == null ? null : departementLabel(String(r[3])), r[0] === null ? null : String(r[0])]);
      searched = code.toUpperCase();
    } catch (e) {
      error = readableError(e);
    } finally {
      busy = false;
    }
  }

  const shown = $derived(rows.map((r) => r.slice(0, 4)));
  const dates = $derived(rows.map((r) => String(r[4])).sort());
  const byYear = $derived.by(() => {
    const m = new Map<string, Set<string>>();
    for (const r of rows) {
      const y = String(r[4]).slice(0, 4);
      if (r[3] !== null) (m.get(y) ?? m.set(y, new Set()).get(y)!).add(String(r[3]));
    }
    return [...m].sort(([a], [b]) => a.localeCompare(b));
  });
  const years = $derived(byYear.map(([y]) => y));
  const allDeps = $derived([...new Set(byYear.flatMap(([, d]) => [...d]))]);
  const faithful = $derived(years.length > 1 && byYear.every(([, d]) => allDeps.length === 1 || [...d].some((x) => byYear.every(([, dd]) => dd.has(x)))));

  const sexSpec = $derived(
    rateChartSpec({
      title: 'Sex-ratio des poussins bagués : part de femelles',
      subtitle: subtitleOf(filters, cat, [{ label: 'poussins sexés', value: sex.rows.reduce((s, r) => s + r.n, 0) }], generated, { year: false }),
      firstColumn: 'Espèce et saison',
      items: rateItems(sex.rows.map((r) => ({ key: `${r.species}-${r.year}`, label: `${codeLabel('species', r.species)} ${r.year}`, k: r.k, n: r.n }))),
      names: { k: 'Femelles', n: 'Poussins sexés (n)', rate: 'Part de femelles' },
      xLabel: 'Part de femelles, intervalle de Wilson à 95 %',
    }),
  );
  const melSpec = $derived(
    rateChartSpec({
      title: `Part des busards cendrés mélaniques, par ${byDepartement ? 'département' : 'région'}`,
      subtitle: subtitleOf(filters, cat, [{ label: 'observations de busards cendrés', value: mel.rows.reduce((s, r) => s + r.n, 0) }], generated, { year: false }),
      firstColumn: byDepartement ? 'Département' : 'Région',
      items: rateItems(mel.rows.map((r) => ({ key: r.key, label: byDepartement ? departementLabel(r.key) : (cat?.regions.find((o) => o.value === r.key)?.label ?? r.key), k: r.k, n: r.n }))),
      names: { k: 'Mélaniques', n: 'Observations (n)', rate: 'Part de mélaniques' },
      xLabel: 'Part des observations, intervalle de Wilson à 95 %',
    }),
  );
</script>

<AnalysisPage title="Marques et bagues" lead="Historique d’une marque alaire ou d’une bague, sex-ratio des poussins bagués et part des oiseaux mélaniques." showYear={false} cross={false}>
  <section class="card">
    <h2>Historique d’une marque</h2>
    <form onsubmit={search} class="form">
      <div class="input">
        <TextField label="Code de marque ou numéro de bague" bind:value={input} placeholder="R12" autocomplete="off" type="search" mono testid={TID.tags.search} />
      </div>
      <Button type="submit" variant="primary" icon={SearchIcon} loading={busy} testid={TID.tags.submit}>Rechercher</Button>
    </form>
    {#if error}<p class="error" role="alert">{error}</p>{/if}

    {#if searched}
      {#if rows.length === 0}
        <div data-testid={TID.tags.empty}><EmptyState title={`Aucune donnée pour ${searched}`} text="Vérifiez le code ou le numéro saisi. Seules les marques lues sont publiées." /></div>
      {:else}
        <div class="result" data-testid={TID.tags.result}>
          <p class="summary">
            <Badge tone="info">{formatInt(rows.length)} contact{rows.length > 1 ? 's' : ''}</Badge>
            Du {formatDate(dates[0])} au {formatDate(dates[dates.length - 1])} · {allDeps.join(', ')}
            {#if years.length > 1}· <strong>{faithful ? 'Fidélité au site : département commun à toutes les saisons' : 'Départements différents selon les saisons'}</strong>{/if}
          </p>
          <ul class="seasons">
            {#each byYear as [y, d] (y)}<li><span class="tnum">{y}</span> {[...d].join(', ')}</li>{/each}
          </ul>
          <StatTable columns={['Date', 'Source', 'Espèce', 'Département']} rows={shown} testid="analysis.tags.table" caption={`Historique de ${searched}`} />
          <div>
            <Button size="sm" onclick={() => { exportNotice(); downloadText(toCsv(['Date', 'Source', 'Espèce', 'Département'], shown), exportFileName('marque', searched, 'csv')); }} testid="analysis.tags.export_csv">Exporter en CSV</Button>
          </div>
        </div>
      {/if}
    {/if}
  </section>

  <div class="grid">
    <StatChart spec={sexSpec} testid="analysis.chart.sex_ratio" filename="sauvbusard-sex-ratio" loading={sex.loading} error={sex.error} />
    <StatChart spec={melSpec} testid="analysis.chart.melanistic" filename="sauvbusard-melaniques" loading={mel.loading} error={mel.error} />
  </div>
</AnalysisPage>

<style>
  .card {
    display: grid;
    gap: var(--space-3);
    padding: var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
    min-width: 0;
  }
  .form {
    display: flex;
    align-items: end;
    gap: var(--space-3);
  }
  .input {
    width: 320px;
  }
  .result {
    display: grid;
    gap: var(--space-3);
  }
  .summary {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: var(--space-2);
    font: var(--text-md);
  }
  .seasons {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2) var(--space-4);
    margin: 0;
    padding: 0;
    list-style: none;
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .seasons .tnum {
    color: var(--text);
    font-weight: 600;
  }
  .grid {
    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: var(--space-4);
    align-items: start;
  }
  .error {
    color: var(--danger);
  }
  @media (max-width: 1279px) {
    .grid {
      grid-template-columns: minmax(0, 1fr);
    }
  }
</style>
