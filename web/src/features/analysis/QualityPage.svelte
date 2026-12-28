<script lang="ts">
  import { liveQuery } from '../../lib/opendata/liveQuery.svelte';
  import { sampleSql } from '../../lib/opendata/queries';
  import { photoShareSql, scoreHistogramSql, unknownShareSql } from '../../lib/opendata/queries.misc';
  import { currentFilters } from '../../lib/opendata/scope.svelte';
  import { subtitleOf } from '../../lib/opendata/scopeLabel';
  import { snapshot } from '../../lib/opendata/snapshot.svelte';
  import { rateChartSpec, rateItems } from '../../lib/opendata/charts';
  import { barsChartSpec } from '../../lib/opendata/charts.pages';
  import AnalysisPage from './components/AnalysisPage.svelte';
  import StatChart from './components/StatChart.svelte';

  const filters = $derived(currentFilters());
  const generated = $derived(snapshot.manifest?.generated_at ?? null);
  const cat = $derived(snapshot.catalog);

  const hist = liveQuery<{ bin: number; n: number }>(() => scoreHistogramSql(filters));
  const photo = liveQuery<{ key: string; k: number; n: number }>(() => photoShareSql(filters));
  const unknown = liveQuery<{ key: string; k: number; n: number }>(() => unknownShareSql(filters));
  const sample = liveQuery<{ nests: number; observations: number }>(() => sampleSql(filters));

  const bins = $derived(
    Array.from({ length: 10 }, (_, i) => {
      const n = hist.rows.find((r) => r.bin === i)?.n ?? 0;
      return { label: `${(i / 10).toFixed(1).replace('.', ',')} à ${((i + 1) / 10).toFixed(1).replace('.', ',')}`, tick: (i / 10).toFixed(1).replace('.', ','), value: n };
    }),
  );
  const histSpec = $derived(
    barsChartSpec({
      title: 'Distribution des scores des observations',
      subtitle: subtitleOf(filters, cat, [{ label: 'observations', value: sample.rows[0]?.observations ?? 0 }], generated),
      items: hist.rows.length ? bins : [],
      horizontal: false,
      valueLabel: 'Observations',
      xLabel: 'Score de confirmation, tranches de 0,1 (début de la tranche)',
      summary: 'Histogramme des scores en dix classes de 0,1.',
    }),
  );

  function share(title: string, rows: { key: string; k: number; n: number }[], names: { k: string; n: string; rate: string }, x: string) {
    return rateChartSpec({
      title,
      subtitle: subtitleOf(filters, cat, [{ label: 'observations', value: rows.reduce((s, r) => s + r.n, 0) }], generated, { year: false }),
      firstColumn: 'Saison',
      items: rateItems(rows.map((r) => ({ key: r.key, label: r.key, k: r.k, n: r.n }))),
      names,
      xLabel: x,
    });
  }
  const photoSpec = $derived(share('Part des observations avec photo', photo.rows, { k: 'Avec photo', n: 'Observations (n)', rate: 'Part avec photo' }, 'Part des observations, avec marge d’incertitude'));
  const unknownSpec = $derived(share('Part des observations d’espèce indéterminée', unknown.rows, { k: 'Indéterminées', n: 'Observations (n)', rate: 'Part indéterminée' }, 'Part des observations, avec marge d’incertitude'));
</script>

<AnalysisPage title="Qualité des données" lead="Fiabilité des observations publiées : scores de confirmation, photos et espèces indéterminées." cross={false}>
  <div class="grid">
    <StatChart spec={histSpec} testid="analysis.chart.score" filename="sauvbusard-scores" loading={hist.loading} error={hist.error} />
    <StatChart spec={photoSpec} testid="analysis.chart.photo_share" filename="sauvbusard-part-photo" badge="Toutes saisons" loading={photo.loading} error={photo.error} />
    <StatChart spec={unknownSpec} testid="analysis.chart.unknown_share" filename="sauvbusard-part-indeterminee" badge="Toutes saisons" loading={unknown.loading} error={unknown.error} />
  </div>
</AnalysisPage>

<style>
  .grid {
    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: var(--space-4);
    align-items: start;
  }
  @media (max-width: 1279px) {
    .grid {
      grid-template-columns: minmax(0, 1fr);
    }
  }
</style>
