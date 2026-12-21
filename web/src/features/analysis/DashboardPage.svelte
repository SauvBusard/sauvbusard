<script lang="ts">
  import Chart from './components/Chart.svelte';
  import FilterBar from './components/FilterBar.svelte';
  import MapView from './components/MapView.svelte';
  import { weeklyLines, type SerieRow } from '../../lib/opendata/charts';
  import { filters } from '../../lib/opendata/filters.svelte';
  import { observationCountSql, phenologyDashboardSql, tilesSql } from '../../lib/opendata/queries';
  import { snapshot } from '../../lib/opendata/snapshot.svelte';
  import { TID } from './testids';
  import { percent } from '../../lib/opendata/stats';
  import { liveQuery } from '../../lib/opendata/liveQuery.svelte';

  interface Tiles extends Record<string, number | null> {
    pairs_observed: number;
    nests_located: number;
    nests_with_intervention: number;
    nests_failed: number;
    nests_success: number;
    fledged_total: number;
    fledged_thanks_to_protection: number;
  }

  const tiles = liveQuery<Tiles>(() => tilesSql({ ...filters }));
  const obsCount = liveQuery<{ observations: number }>(() => observationCountSql({ ...filters }));
  const pheno = liveQuery<SerieRow & Record<string, string | number>>(() => phenologyDashboardSql({ ...filters }));

  const t = $derived(tiles.rows[0]);
  const finished = $derived(t ? t.nests_success + t.nests_failed : 0);
  const items = $derived(
    t
      ? [
          ['pairs_observed', 'Couples observés', String(t.pairs_observed)],
          ['nests_located', 'Nids localisés', String(t.nests_located)],
          ['nests_with_intervention', 'Nids avec intervention', String(t.nests_with_intervention)],
          ['nests_success', 'Nids avec succès', String(t.nests_success)],
          ['nests_failed', 'Nids en échec', String(t.nests_failed)],
          ['success_rate', 'Taux de succès', finished ? percent(t.nests_success / finished) : '-'],
          ['fledged_total', "Jeunes à l'envol", String(t.fledged_total)],
          ['fledged_thanks_to_protection', 'Dont grâce à la protection', String(t.fledged_thanks_to_protection)],
          ['observations', 'Observations', String(obsCount.rows[0]?.observations ?? 0)],
        ]
      : [],
  );

  const generated = $derived(
    snapshot.manifest
      ? new Intl.DateTimeFormat('fr-FR', { dateStyle: 'long', timeZone: 'Europe/Paris' }).format(new Date(snapshot.manifest.generated_at))
      : '',
  );
  const phenoOptions = $derived(weeklyLines(pheno.rows as SerieRow[]));
</script>

<h1>Tableau de bord</h1>
<p class="lead" data-testid={TID.dash.snapshotDate}>Données du {generated}</p>

<FilterBar />

{#if tiles.error}<p class="error" role="alert">{tiles.error}</p>{/if}
<div class="tiles">
  {#each items as [key, label, value] (key)}
    <div class="tile card" data-testid={TID.dash.tile(key as string)}>
      <div class="value">{value}</div>
      <div class="label">{label}</div>
    </div>
  {/each}
</div>

<MapView />

<Chart
  options={phenoOptions}
  testid={TID.dash.phenology}
  title="Phénologie hebdomadaire"
  filename="sauvbusard-phenologie"
/>

<style>
  .tiles {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(170px, 1fr));
    gap: 0.75rem;
    margin-bottom: 1rem;
  }
  .tile {
    margin: 0;
    text-align: center;
  }
  .value {
    font-size: 1.8rem;
    font-weight: 700;
    font-variant-numeric: tabular-nums;
  }
  .label {
    color: var(--muted);
    font-size: 0.9rem;
  }
</style>
