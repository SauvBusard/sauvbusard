<script lang="ts">
  import { liveQuery } from '../../lib/opendata/liveQuery.svelte';
  import { DRONE_DIM, MOVES_DIM, agreementSql, lossesSql, productivitySql } from '../../lib/opendata/queries.repro';
  import { FINISHED, protectionSql, rateBySql, type CrossKey } from '../../lib/opendata/queries';
  import { currentFilters, scope, setCross } from '../../lib/opendata/scope.svelte';
  import { subtitleOf } from '../../lib/opendata/scopeLabel';
  import { codeLabel, departementLabel, snapshot } from '../../lib/opendata/snapshot.svelte';
  import { studentFromMoments } from '../../lib/opendata/stats';
  import { pairedRateChartSpec, rateChartSpec, rateItems, type RateColumns } from '../../lib/opendata/charts';
  import { barsChartSpec, meanChartSpec, type MeanItem } from '../../lib/opendata/charts.pages';
  import { formatInt } from '../../lib/ui/format';
  import AnalysisPage from './components/AnalysisPage.svelte';
  import StatChart from './components/StatChart.svelte';

  type RateRow = { key: string; nests: number; successes: number; failures: number; finished: number; fledged: number };
  type AgreeRow = { key: string; k: number; n: number };

  const filters = $derived(currentFilters());
  const generated = $derived(snapshot.manifest?.generated_at ?? null);
  const cat = $derived(snapshot.catalog);

  const rate = (dim: string, ignore: CrossKey[] = [], ignoreDepartement = false) =>
    liveQuery<RateRow>(() => rateBySql(dim, filters, { ignore, ignoreDepartement, extra: [FINISHED] }));

  const habitats = rate('habitat', ['habitat']);
  const methods = rate('protection_method');
  const deps = rate('departement_code', ['departement']);
  const sectors = rate('sector_id');
  const moves = liveQuery<RateRow>(() => rateBySql(MOVES_DIM, filters, { extra: [FINISHED] }));
  const drone = liveQuery<RateRow>(() => rateBySql(DRONE_DIM, filters, { extra: [FINISHED] }));
  const protection = liveQuery<{ habitat: string; protected: boolean; nests: number; successes: number; fledged_per_nest: number }>(() => protectionSql(filters));
  const productivity = liveQuery<{ key: string; n_all: number; s_all: number; q_all: number; n_ok: number; s_ok: number; q_ok: number }>(() => productivitySql(filters));
  const losses = liveQuery<{ nests: number; chicks_max: number; eggs_unhatched: number; chicks_dead_in_nest: number; chicks_missing: number; dead_after_fledging: number }>(() => lossesSql(filters));
  const agreeDep = liveQuery<AgreeRow>(() => agreementSql('departement_code', filters, ['departement']));
  const agreeSector = liveQuery<AgreeRow>(() => agreementSql('sector_id', filters));

  const short = (text: string) => (text.length > 30 ? `${text.split(' / ')[0]!.slice(0, 29).trimEnd()}…` : text);
  const sectorName = (code: string) => cat?.sectors.find((s) => s.value === code)?.label ?? code;
  const total = (rows: RateRow[]) => [{ label: 'nids terminés', value: rows.reduce((s, r) => s + r.finished, 0) }];

  function successSpec(title: string, first: string, rows: RateRow[], label: (k: string) => string, selected: string | null = null) {
    const used = rows.filter((r) => r.finished > 0);
    return rateChartSpec({
      title,
      subtitle: subtitleOf(filters, cat, total(rows), generated),
      firstColumn: first,
      items: rateItems(used.map((r) => ({ key: r.key, label: label(r.key), k: r.successes, n: r.finished }))),
      selected,
    });
  }

  const hitsOf = (rows: RateRow[], label: (k: string) => string, id: string) =>
    rows.filter((r) => r.finished > 0).map((r) => ({ label: label(r.key), key: r.key, name: label(r.key), testid: `analysis.chart.${id}.row.${r.key}` }));

  const movesLabel = (k: string) => (k === '0' ? 'Aucun déplacement' : k === '1' ? '1 déplacement' : '2 déplacements ou plus');
  const droneLabel = (k: string) => (k === 'yes' ? 'Drone utilisé' : 'Drone non utilisé');
  const methodLabel = (k: string) => short(codeLabel('protection_method', k));
  const habitatLabel = (k: string) => short(codeLabel('habitat', k));

  const habitatSpec = $derived(successSpec('Succès par culture', 'Culture', habitats.rows, habitatLabel, scope.cross.habitat ?? null));
  const methodSpec = $derived(successSpec('Succès par méthode de protection', 'Méthode', methods.rows, methodLabel));
  const depSpec = $derived(successSpec('Succès par département', 'Département', deps.rows, departementLabel, scope.cross.departement ?? null));
  const sectorSpec = $derived(successSpec('Succès par secteur', 'Secteur', sectors.rows, sectorName));
  const movesSpec = $derived(successSpec('Déplacements du nid et succès', 'Déplacements', moves.rows, movesLabel));
  const droneSpec = $derived(successSpec('Usage du drone et succès', 'Drone', drone.rows, droneLabel));

  const protectionSpec = $derived(
    pairedRateChartSpec({
      title: 'Protection contre absence d’intervention, à culture égale',
      subtitle: subtitleOf(filters, cat, [{ label: 'nids terminés', value: protection.rows.reduce((s, r) => s + r.nests, 0) }], generated),
      firstColumn: 'Culture',
      withLabel: 'Protégé',
      withoutLabel: 'Sans intervention',
      items: protection.rows.map((r) => ({ label: habitatLabel(r.habitat), group: r.protected ? ('with' as const) : ('without' as const), k: r.successes, n: r.nests })),
    }),
  );

  const productivitySpec = $derived.by(() => {
    const items: MeanItem[] = productivity.rows.flatMap((r) => {
      const label = codeLabel('species', r.key);
      return [
        { label, group: 'all' as const, m: studentFromMoments(r.n_all, r.s_all, r.q_all) },
        { label, group: 'ok' as const, m: studentFromMoments(r.n_ok, r.s_ok, r.q_ok) },
      ];
    });
    return meanChartSpec({
      title: 'Productivité : jeunes à l’envol par nid',
      subtitle: subtitleOf(filters, cat, [{ label: 'nids terminés', value: productivity.rows.reduce((s, r) => s + r.n_all, 0) }], generated),
      items,
      allLabel: 'Par nid suivi',
      okLabel: 'Par nid réussi',
    });
  });

  const lossesSpec = $derived.by(() => {
    const l = losses.rows[0];
    const max = l?.chicks_max ?? 0;
    const entries: [string, number | undefined][] = [
      ['Œufs non éclos', l?.eggs_unhatched],
      ['Poussins morts au nid', l?.chicks_dead_in_nest],
      ['Poussins disparus', l?.chicks_missing],
      ['Morts après l’envol', l?.dead_after_fledging],
    ];
    return barsChartSpec({
      title: 'Causes de pertes rapportées au maximum de poussins',
      subtitle: subtitleOf(filters, cat, [{ label: 'nids terminés', value: l?.nests ?? 0 }, { label: 'poussins au maximum', value: max }], generated),
      items: max > 0 && entries.some(([, v]) => (v ?? 0) > 0) ? entries.map(([label, v]) => ({ label, value: (v ?? 0) / max, count: v ?? 0 })) : [],
      horizontal: true,
      percent: true,
      valueLabel: 'Part du maximum de poussins',
      xLabel: 'Cause',
      countLabel: 'Effectif',
      summary: `${formatInt(max)} poussins au maximum sur ${formatInt(l?.nests ?? 0)} nids terminés.`,
    });
  });

  const agreementNames: RateColumns = { k: 'Accord', n: 'Nids renseignés (n)', rate: 'Part d’accord' };
  function agreeSpec(title: string, first: string, rows: AgreeRow[], label: (k: string) => string) {
    return rateChartSpec({
      title,
      subtitle: subtitleOf(filters, cat, [{ label: 'nids renseignés', value: rows.reduce((s, r) => s + r.n, 0) }], generated),
      firstColumn: first,
      items: rateItems(rows.map((r) => ({ key: r.key, label: label(r.key), k: r.k, n: r.n }))),
      names: agreementNames,
      xLabel: 'Part d’accord de l’agriculteur, intervalle de Wilson à 95 %',
    });
  }
  const agreeDepSpec = $derived(agreeSpec('Accord de l’agriculteur par département', 'Département', agreeDep.rows, departementLabel));
  const agreeSectorSpec = $derived(agreeSpec('Accord de l’agriculteur par secteur', 'Secteur', agreeSector.rows, sectorName));
</script>

<AnalysisPage title="Reproduction" lead="Succès de reproduction, efficacité des protections, productivité et pertes. Un nid est terminé lorsqu’il a réussi ou échoué.">
  <div class="grid">
    <StatChart
      spec={habitatSpec}
      testid="analysis.chart.success_habitat"
      filename="sauvbusard-succes-par-culture"
      loading={habitats.loading}
      error={habitats.error}
      hits={hitsOf(habitats.rows, habitatLabel, 'success_habitat')}
      selectedKey={scope.cross.habitat ?? null}
      onhit={(key) => setCross('habitat', scope.cross.habitat === key ? null : key)}
    />
    <StatChart spec={methodSpec} testid="analysis.chart.success_method" filename="sauvbusard-succes-par-methode" loading={methods.loading} error={methods.error} />
    <StatChart spec={protectionSpec} testid="analysis.chart.protection" filename="sauvbusard-protection" loading={protection.loading} error={protection.error} />
    <StatChart spec={productivitySpec} testid="analysis.chart.productivity" filename="sauvbusard-productivite" loading={productivity.loading} error={productivity.error} />
    <StatChart
      spec={depSpec}
      testid="analysis.chart.success_departement"
      filename="sauvbusard-succes-par-departement"
      loading={deps.loading}
      error={deps.error}
      hits={hitsOf(deps.rows, departementLabel, 'success_departement')}
      selectedKey={scope.cross.departement ?? null}
      onhit={(key) => setCross('departement', scope.cross.departement === key ? null : key)}
    />
    <StatChart spec={sectorSpec} testid="analysis.chart.success_sector" filename="sauvbusard-succes-par-secteur" loading={sectors.loading} error={sectors.error} emptyText="Aucun nid terminé n’est rattaché à un secteur pour ces filtres." />
    <StatChart spec={lossesSpec} testid="analysis.chart.losses" filename="sauvbusard-causes-de-pertes" loading={losses.loading} error={losses.error} emptyText="Aucune perte n’est renseignée pour ces filtres." />
    <StatChart spec={movesSpec} testid="analysis.chart.moves" filename="sauvbusard-deplacements" loading={moves.loading} error={moves.error} />
    <StatChart spec={droneSpec} testid="analysis.chart.drone" filename="sauvbusard-drone" loading={drone.loading} error={drone.error} />
    <StatChart spec={agreeDepSpec} testid="analysis.chart.agreement_departement" filename="sauvbusard-accord-departement" loading={agreeDep.loading} error={agreeDep.error} />
    <StatChart spec={agreeSectorSpec} testid="analysis.chart.agreement_sector" filename="sauvbusard-accord-secteur" loading={agreeSector.loading} error={agreeSector.error} emptyText="Aucun accord d’agriculteur renseigné pour un secteur." />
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
