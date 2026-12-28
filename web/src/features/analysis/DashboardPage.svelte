<script lang="ts">
  import { fieldLabel } from '../../lib/glossary';
  import Tile from '../../lib/ui/Tile.svelte';
  import { liveQuery } from '../../lib/opendata/liveQuery.svelte';
  import { PHENOLOGY_LABELS, phenologySql, protectionSql, rateBySql, sampleSql, yearlyObservationsSql, yearlyTilesSql, FINISHED, type PhenologyMeasure } from '../../lib/opendata/queries';
  import { palette } from '../../lib/opendata/plot.svelte';
  import { currentFilters, scope, setCross } from '../../lib/opendata/scope.svelte';
  import { subtitleOf } from '../../lib/opendata/scopeLabel';
  import { codeLabel, snapshot } from '../../lib/opendata/snapshot.svelte';
  import { baselineOf, MIN_N, relativeChange, wilson } from '../../lib/opendata/stats';
  import { pairedRateChartSpec, rateChartSpec, rateItems, weeklyChartSpec, type SerieRow } from '../../lib/opendata/charts';
  import { formatInt, formatPercent, NNBSP } from '../../lib/ui/format';
  import { TID } from './testids';
  import AnalysisPage from './components/AnalysisPage.svelte';
  import MapPanel from './components/MapPanel.svelte';
  import StatChart from './components/StatChart.svelte';

  type Yearly = {
    year: number;
    pairs_observed: number;
    nests_located: number;
    nests_with_intervention: number;
    nests_failed: number;
    nests_success: number;
    fledged_total: number;
    fledged_thanks_to_protection: number;
  };

  const filters = $derived(currentFilters());
  const generated = $derived(snapshot.manifest?.generated_at ?? null);
  const p = $derived(palette());

  const yearly = liveQuery<Yearly>(() => yearlyTilesSql(filters));
  const obsYearly = liveQuery<{ year: number; observations: number }>(() => yearlyObservationsSql(filters));
  const sample = liveQuery<{ nests: number; observations: number }>(() => sampleSql(filters));
  const pheno = liveQuery<SerieRow & Record<string, string | number>>(() => phenologySql(filters, ['observations', 'laying', 'fledging', 'harvest']));
  const habitats = liveQuery<{ key: string; nests: number; successes: number; failures: number; finished: number; fledged: number }>(() =>
    rateBySql('habitat', filters, { ignore: ['habitat'], extra: [FINISHED] }),
  );
  const protection = liveQuery<{ habitat: string; protected: boolean; nests: number; successes: number; fledged_per_nest: number }>(() => protectionSql(filters));

  type Key = Exclude<keyof Yearly, 'year'>;

  const current = $derived.by(() => {
    const rows = yearly.rows;
    const keys: Key[] = ['pairs_observed', 'nests_located', 'nests_with_intervention', 'nests_failed', 'nests_success', 'fledged_total', 'fledged_thanks_to_protection'];
    const sum = (key: Key, list: Yearly[]) => list.reduce((s, r) => s + (r[key] ?? 0), 0);
    const picked = filters.year === null ? rows : rows.filter((r) => r.year === filters.year);
    const totals = Object.fromEntries(keys.map((k) => [k, sum(k, picked)])) as Record<Key, number>;
    return totals;
  });

  const baseline = $derived.by(() => {
    if (filters.year === null) return null;
    const by = (key: Key) => new Map(yearly.rows.map((r) => [r.year, r[key] ?? 0]));
    const years = baselineOf(by('pairs_observed'), filters.year).years;
    if (!years.length) return null;
    const rate = (r: Yearly) => (r.nests_success + r.nests_failed ? r.nests_success / (r.nests_success + r.nests_failed) : null);
    const rates = new Map(yearly.rows.flatMap((r) => (rate(r) === null ? [] : [[r.year, rate(r)!] as const])));
    return {
      years,
      range: years.length === 1 ? `${years[0]}` : `${years[0]}-${years[years.length - 1]}`,
      mean: (key: Key) => baselineOf(by(key), filters.year!).mean,
      rate: baselineOf(rates, filters.year).mean,
    };
  });

  function deltaOf(key: Key): { delta?: string; trend: 'up' | 'down' | 'flat'; tone: 'good' | 'bad' | 'neutral' } {
    if (!baseline) return { trend: 'flat', tone: 'neutral' };
    const change = relativeChange(current[key], baseline.mean(key));
    if (change === null) return { trend: 'flat', tone: 'neutral' };
    const text = `${change > 0 ? '+' : ''}${formatPercent(change)}`;
    return { delta: text, trend: Math.abs(change) < 0.005 ? 'flat' : change > 0 ? 'up' : 'down', tone: 'neutral' };
  }

  const finished = $derived(current.nests_success + current.nests_failed);
  const rate = $derived(wilson(current.nests_success, finished));
  const rateDelta = $derived.by(() => {
    if (!baseline || baseline.rate === null || rate.rate === null) return null;
    const pts = (rate.rate - baseline.rate) * 100;
    return { text: `${pts > 0 ? '+' : ''}${Math.round(pts)}${NNBSP}pt`, trend: Math.abs(pts) < 0.5 ? ('flat' as const) : pts > 0 ? ('up' as const) : ('down' as const) };
  });

  const phenoSpec = $derived(
    weeklyChartSpec(pheno.rows as SerieRow[], {
      title: 'Phénologie hebdomadaire (nombre par semaine)',
      height: 430,
      order: (['observations', 'laying', 'fledging', 'harvest'] as PhenologyMeasure[]).map((m) => PHENOLOGY_LABELS[m]),
      subtitle: subtitleOf(filters, snapshot.catalog, [{ label: 'observations', value: sample.rows[0]?.observations ?? 0 }, { label: 'nids', value: sample.rows[0]?.nests ?? 0 }], generated),
      colors: Object.fromEntries((['observations', 'laying', 'fledging', 'harvest'] as PhenologyMeasure[]).map((m, i) => [PHENOLOGY_LABELS[m], p.series[i]!])),
      selected: scope.cross.week ?? null,
    }),
  );

  const habitatSpec = $derived(
    rateChartSpec({
      title: `Succès par ${fieldLabel('habitat').toLowerCase()}`,
      subtitle: subtitleOf(filters, snapshot.catalog, [{ label: 'nids terminés', value: habitats.rows.reduce((s, r) => s + r.finished, 0) }], generated),
      firstColumn: fieldLabel('habitat'),
      items: rateItems(habitats.rows.map((r) => ({ key: r.key, label: codeLabel('habitat', r.key), k: r.successes, n: r.finished }))),
      selected: scope.cross.habitat ?? null,
    }),
  );

  const protectionSpec = $derived(
    pairedRateChartSpec({
      title: `Protection contre absence d’intervention, à ${fieldLabel('habitat').toLowerCase()} égal`,
      subtitle: subtitleOf(filters, snapshot.catalog, [{ label: 'nids terminés', value: protection.rows.reduce((s, r) => s + r.nests, 0) }], generated),
      firstColumn: fieldLabel('habitat'),
      withLabel: 'Protégé',
      withoutLabel: 'Sans intervention',
      items: protection.rows.map((r) => ({ label: codeLabel('habitat', r.habitat), group: r.protected ? ('with' as const) : ('without' as const), k: r.successes, n: r.nests })),
    }),
  );

  const habitatHits = $derived(
    habitats.rows.map((r) => ({ label: codeLabel('habitat', r.key), key: r.key, name: codeLabel('habitat', r.key), testid: `analysis.chart.success_habitat.row.${r.key}` })),
  );

  const tiles = $derived([
    { key: 'pairs_observed', label: 'Couples observés', value: formatInt(current.pairs_observed), ...deltaOf('pairs_observed') },
    { key: 'nests_located', label: 'Nids localisés', value: formatInt(current.nests_located), ...deltaOf('nests_located') },
    { key: 'nests_with_intervention', label: 'Nids avec intervention', value: formatInt(current.nests_with_intervention), ...deltaOf('nests_with_intervention') },
    { key: 'nests_success', label: 'Nids avec succès', value: formatInt(current.nests_success), ...deltaOf('nests_success') },
    { key: 'nests_failed', label: 'Nids en échec', value: formatInt(current.nests_failed), ...deltaOf('nests_failed') },
  ]);
  const intervalText = $derived(
    finished === 0 ? undefined : finished < MIN_N ? `Trop peu de nids (${formatInt(finished)}) pour conclure` : `Marge d’incertitude : ${formatPercent(rate.low)} à ${formatPercent(rate.high)}`,
  );
  const ready = $derived(yearly.ready);
  const fledgedDelta = $derived(deltaOf('fledged_total'));
</script>

<AnalysisPage title="Tableau de bord" lead="Bilan de la saison pour la zone choisie. Un clic ou une brosse sur un graphe filtre les autres.">
  {#if yearly.error}<p class="error" role="alert">{yearly.error}</p>{/if}
  {#if baseline}
    <p class="baseline">Variation par rapport à la moyenne des saisons {baseline.range}.</p>
  {/if}
  <h2 class="sr-only">Chiffres clés</h2>
  <div class="clusters" aria-busy={!ready} data-testid={TID.tiles}>
    <div class="headline">
      <div class={{ weak: finished < MIN_N }}>
        <Tile
          size="headline"
          loading={!ready}
          label="Taux de succès"
          value={finished ? formatPercent(rate.rate) : '–'}
          delta={rateDelta?.text}
          trend={rateDelta?.trend ?? 'flat'}
          interval={intervalText}
          intervalHint="Marge d’incertitude à 95 % (intervalle de Wilson) : la part réelle a 95 chances sur 100 de se trouver dans cette fourchette."
          n={finished}
          testid="analysis.tile.success_rate"
        />
      </div>
      <Tile size="headline" loading={!ready} label="Jeunes à l'envol" value={formatInt(current.fledged_total)} delta={fledgedDelta.delta} trend={fledgedDelta.trend} testid="analysis.tile.fledged_total" />
    </div>
    <div class="tiles">
      {#each tiles as t (t.key)}
        <Tile loading={!ready} label={t.label} value={t.value} delta={t.delta} trend={t.trend} deltaTone={t.tone} testid={`analysis.tile.${t.key}`} />
      {/each}
      <Tile loading={!ready} label="Dont grâce à la protection" value={formatInt(current.fledged_thanks_to_protection)} testid="analysis.tile.fledged_thanks_to_protection" />
    </div>
  </div>

  <h2 class="sr-only">Graphiques</h2>
  <div class="grid">
    <StatChart
      spec={phenoSpec}
      testid="analysis.chart.phenology"
      filename="sauvbusard-phenologie"
      loading={pheno.loading}
      error={pheno.error}
      brush={{ selected: scope.cross.week ?? null, onbrush: (r) => setCross('week', r) }}
    />
    <MapPanel />
    <StatChart
      spec={habitatSpec}
      testid="analysis.chart.success_habitat"
      filename="sauvbusard-succes-par-culture"
      loading={habitats.loading}
      error={habitats.error}
      hits={habitatHits}
      selectedKey={scope.cross.habitat ?? null}
      onhit={(key) => setCross('habitat', scope.cross.habitat === key ? null : key)}
    />
    <StatChart spec={protectionSpec} testid="analysis.chart.protection" filename="sauvbusard-protection" loading={protection.loading} error={protection.error} />
  </div>
</AnalysisPage>

<style>
  .clusters {
    display: grid;
    gap: var(--space-3);
  }
  .headline {
    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: var(--space-3);
  }
  .tiles {
    display: grid;
    grid-template-columns: repeat(6, minmax(0, 1fr));
    gap: var(--space-3);
  }
  .headline > :global(*),
  .tiles > :global(*) {
    min-width: 0;
  }
  .weak :global(.value) {
    color: var(--text-muted);
  }
  .baseline {
    margin-bottom: calc(-1 * var(--space-2));
    font: var(--text-sm);
    color: var(--text-muted);
  }
  .grid {
    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: var(--space-4);
    align-items: start;
  }
  @media (max-width: 1279px) {
    .tiles {
      grid-template-columns: repeat(3, minmax(0, 1fr));
    }
    .grid {
      grid-template-columns: minmax(0, 1fr);
    }
  }
  .error {
    color: var(--danger);
  }
</style>
