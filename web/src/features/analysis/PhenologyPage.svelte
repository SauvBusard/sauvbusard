<script lang="ts">
  import { fieldLabel } from '../../lib/glossary';
  import Switch from '../../lib/ui/Switch.svelte';
  import Select from '../../lib/ui/Select.svelte';
  import { liveQuery } from '../../lib/opendata/liveQuery.svelte';
  import { harvestSql, PHENOLOGY_LABELS, phenologySql, phenologyYearsSql, sampleSql, type PhenologyMeasure } from '../../lib/opendata/queries';
  import { palette } from '../../lib/opendata/plot.svelte';
  import { currentFilters, scope, setCross, updateScope } from '../../lib/opendata/scope.svelte';
  import { subtitleOf } from '../../lib/opendata/scopeLabel';
  import { codeLabel, snapshot } from '../../lib/opendata/snapshot.svelte';
  import { rateChartSpec, rateItems, weeklyChartSpec, type SerieRow } from '../../lib/opendata/charts';
  import { formatInt, formatPercent } from '../../lib/ui/format';
  import AnalysisPage from './components/AnalysisPage.svelte';
  import StatChart from './components/StatChart.svelte';
  import StatTable from './components/StatTable.svelte';

  const MEASURES = Object.keys(PHENOLOGY_LABELS) as PhenologyMeasure[];

  let measure = $state<PhenologyMeasure>('observations');

  const filters = $derived(currentFilters());
  const generated = $derived(snapshot.manifest?.generated_at ?? null);
  const p = $derived(palette());

  const weekly = liveQuery<SerieRow & Record<string, string | number>>(() => (scope.compare ? phenologyYearsSql(measure, filters) : phenologySql(filters, MEASURES)));
  const harvest = liveQuery<{ habitat: string; nests: number; median_days: number | null; harvest_before_fledging: number }>(() => harvestSql(filters));
  const sample = liveQuery<{ nests: number; observations: number }>(() => sampleSql(filters));

  const sizes = $derived([
    { label: 'observations', value: sample.rows[0]?.observations ?? 0 },
    { label: 'nids', value: sample.rows[0]?.nests ?? 0 },
  ]);

  const colors = $derived.by(() => {
    if (scope.compare) {
      const years = [...new Set(weekly.rows.map((r) => r.serie))].sort();
      const ramp = p.ramp;
      return Object.fromEntries(years.map((y, i) => [y, years.length <= 1 ? ramp[3]! : ramp[Math.round((i / (years.length - 1)) * 3)]!]));
    }
    return Object.fromEntries(MEASURES.map((m, i) => [PHENOLOGY_LABELS[m], p.series[i % p.series.length]!]));
  });

  const spec = $derived(
    weeklyChartSpec(weekly.rows as SerieRow[], {
      title: scope.compare ? `${PHENOLOGY_LABELS[measure]} par semaine, une courbe par saison` : 'Phénologie hebdomadaire (nombre par semaine)',
      order: MEASURES.map((m) => PHENOLOGY_LABELS[m]),
      height: 360,
      subtitle: subtitleOf(filters, snapshot.catalog, sizes, generated, { year: !scope.compare }),
      colors,
      selected: scope.cross.week ?? null,
      emphasis: scope.compare ? [...new Set(weekly.rows.map((r) => r.serie))].sort().pop() : undefined,
    }),
  );

  const harvestItems = $derived(
    rateItems(harvest.rows.map((r) => ({ key: r.habitat, label: codeLabel('habitat', r.habitat), k: r.harvest_before_fledging, n: r.nests }))),
  );
  const harvestSpec = $derived(
    rateChartSpec({
      title: 'Part des nids dont la moisson précède l’envol',
      subtitle: subtitleOf(filters, snapshot.catalog, [{ label: 'nids avec dates d’envol et de moisson', value: harvest.rows.reduce((s, r) => s + r.nests, 0) }], generated),
      firstColumn: fieldLabel('habitat'),
      items: harvestItems,
      xLabel: 'Part des nids, intervalle de Wilson à 95 %',
      names: { k: 'Moisson avant envol', n: 'Nids (n)', rate: 'Part' },
      color: (pal) => () => pal.series[3]!,
    }),
  );
  const medianRows = $derived(
    harvest.rows.map((r) => [codeLabel('habitat', r.habitat), r.nests, r.median_days, r.harvest_before_fledging, r.nests ? formatPercent(r.harvest_before_fledging / r.nests) : null]),
  );
</script>

<AnalysisPage title="Phénologie" showYear={!scope.compare} lead="Calendrier hebdomadaire des observations, pontes, envols et moissons, et fenêtre de risque de la moisson.">
  <div class="toolbar">
    <Switch label="Superposer les saisons" checked={scope.compare} onclick={() => updateScope({ compare: !scope.compare, year: scope.compare ? scope.year : null })} testid="analysis.compare_years" />
    {#if scope.compare}
      <div class="measure">
        <Select label="Mesure" value={measure} options={MEASURES.map((m) => ({ value: m, label: PHENOLOGY_LABELS[m] }))} onchange={(e) => (measure = e.currentTarget.value as PhenologyMeasure)} testid="analysis.phenology.measure" />
      </div>
    {/if}
  </div>

  <StatChart
    {spec}
    testid="analysis.chart.phenology"
    filename={scope.compare ? `sauvbusard-phenologie-saisons-${measure}` : 'sauvbusard-phenologie'}
    loading={weekly.loading}
    error={weekly.error}
    brush={{ selected: scope.cross.week ?? null, onbrush: (r) => setCross('week', r) }}
  />

  <div class="grid">
    <StatChart spec={harvestSpec} testid="analysis.chart.harvest_before_fledging" filename="sauvbusard-moisson-avant-envol" loading={harvest.loading} error={harvest.error} />
    <section class="card">
      <h2>Fenêtre entre l’envol et la moisson</h2>
      <p class="muted">Médiane de la durée entre la date d’envol et la date de moisson. Un nombre négatif signifie une moisson avant l’envol. Nids dont les deux dates sont connues, {formatInt(harvest.rows.reduce((s, r) => s + r.nests, 0))} au total.</p>
      <StatTable columns={[fieldLabel('habitat'), 'Nids', 'Médiane envol → moisson (jours)', 'Moisson avant envol', 'Part']} rows={medianRows} testid="analysis.harvest_window.table" caption="Fenêtre entre l’envol et la moisson" />
    </section>
  </div>
</AnalysisPage>

<style>
  .toolbar {
    display: flex;
    align-items: end;
    gap: var(--space-6);
  }
  .measure {
    min-width: 220px;
  }
  .grid {
    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: var(--space-4);
    align-items: start;
  }
  .card {
    display: grid;
    gap: var(--space-3);
    padding: var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
  }
  p {
    font: var(--text-sm);
  }
  @media (max-width: 1279px) {
    .grid {
      grid-template-columns: minmax(0, 1fr);
    }
  }
</style>
