<script lang="ts">
  import { liveQuery } from '../../lib/opendata/liveQuery.svelte';
  import { monthlyDaysSql, effortIndexSql, speciesTrendSql } from '../../lib/opendata/queries.effort';
  import { sampleSql } from '../../lib/opendata/queries';
  import { palette } from '../../lib/opendata/plot.svelte';
  import { currentFilters } from '../../lib/opendata/scope.svelte';
  import { subtitleOf } from '../../lib/opendata/scopeLabel';
  import { codeLabel, departementLabel, snapshot } from '../../lib/opendata/snapshot.svelte';
  import { effortIndexSpec, monthlyChartSpec, speciesTrendSpec } from '../../lib/opendata/charts.pages';
  import AnalysisPage from './components/AnalysisPage.svelte';
  import StatChart from './components/StatChart.svelte';

  const filters = $derived(currentFilters());
  const generated = $derived(snapshot.manifest?.generated_at ?? null);
  const p = $derived(palette());

  const monthly = liveQuery<{ serie: string; wk: number; n: number }>(() => monthlyDaysSql(filters));
  const index = liveQuery<{ year: number; dep: string; k: number; days: number }>(() => effortIndexSql(filters));
  const trend = liveQuery<{ year: number; species: string; k: number; days: number }>(() => speciesTrendSql(filters));
  const sample = liveQuery<{ nests: number; observations: number }>(() => sampleSql(filters));

  const obsSize = $derived([{ label: 'observations', value: sample.rows[0]?.observations ?? 0 }]);
  const sub = $derived((opts: { year?: boolean } = {}) => subtitleOf(filters, snapshot.catalog, obsSize, generated, opts));

  const monthlySpec = $derived.by(() => {
    const years = [...new Set(monthly.rows.map((r) => r.serie))].sort();
    const ramp = [p.seq[1]!, p.seq[2]!, p.seq[3]!, p.seq[4]!];
    const colors = Object.fromEntries(years.map((y, i) => [y, years.length <= 1 ? ramp[3]! : ramp[Math.round((i / (years.length - 1)) * 3)]!]));
    return monthlyChartSpec(
      monthly.rows.map((r) => ({ serie: r.serie, x: r.wk, y: r.n })),
      { title: 'Jours-observateur par mois et par saison', subtitle: sub({ year: false }), colors, yLabel: 'Jours-observateur' },
    );
  });

  const indexSpec = $derived(
    effortIndexSpec(
      index.rows.map((r) => ({ year: r.year, dep: r.dep, label: departementLabel(r.dep), k: r.k, days: r.days })),
      { title: 'Observations pour 100 jours-observateur, par département', subtitle: sub({ year: false }) },
    ),
  );

  const trendSpec = $derived(
    speciesTrendSpec(
      trend.rows.map((r) => ({ species: r.species, label: codeLabel('species', r.species), year: r.year, k: r.k, days: r.days })),
      { title: 'Indice d’abondance corrigé de l’effort, par espèce', subtitle: sub({ year: false }) },
    ),
  );
</script>

<AnalysisPage title="Effort" lead="Un jour-observateur est un couple distinct (observateur, date). L’indice corrigé rapporte les observations à l’effort pour ne pas confondre hausse d’effort et hausse de population." showYear={false}>
  <div class="grid">
    <StatChart spec={monthlySpec} testid="analysis.chart.effort_days" filename="sauvbusard-jours-observateur" loading={monthly.loading} error={monthly.error} />
    <StatChart spec={trendSpec} testid="analysis.chart.effort_trend" filename="sauvbusard-indice-par-espece" loading={trend.loading} error={trend.error} />
  </div>
  <StatChart spec={indexSpec} testid="analysis.chart.effort_index" filename="sauvbusard-indice-effort" loading={index.loading} error={index.error} />
  <p class="note">Les barres d’erreur sont des intervalles de Poisson approchés (Byar) à 95 %. Les valeurs fondées sur moins de 5 observations sont grisées, sans intervalle.</p>
</AnalysisPage>

<style>
  .grid {
    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: var(--space-4);
    align-items: start;
  }
  .note {
    max-width: 90ch;
    color: var(--text-muted);
    font: var(--text-sm);
  }
  @media (max-width: 1279px) {
    .grid {
      grid-template-columns: minmax(0, 1fr);
    }
  }
</style>
