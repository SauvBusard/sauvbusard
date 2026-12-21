<script lang="ts">
  import Chart from './components/Chart.svelte';
  import DataTable from './components/DataTable.svelte';
  import FilterBar from './components/FilterBar.svelte';
  import { habitatChart } from '../../lib/opendata/charts';
  import { filters } from '../../lib/opendata/filters.svelte';
  import { habitatsSql, harvestSql, methodsSql, MIN_PROTECTION_N, protectionSql } from '../../lib/opendata/queries';
  import { codeLabel } from '../../lib/opendata/snapshot.svelte';
  import { percent, round, wilson } from '../../lib/opendata/stats';
  import { TID } from './testids';
  import { liveQuery } from '../../lib/opendata/liveQuery.svelte';

  const habitats = liveQuery<{ habitat: string; nests: number; successes: number; finished: number; fledged: number }>(() => habitatsSql({ ...filters }));
  const protection = liveQuery<{ habitat: string; protected: boolean; nests: number; successes: number; fledged_per_nest: number }>(() => protectionSql({ ...filters }));
  const methods = liveQuery<{ method: string; nests: number; successes: number; fledged_per_nest: number }>(() => methodsSql({ ...filters }));
  const harvest = liveQuery<{ habitat: string; nests: number; median_days: number | null; harvest_before_fledging: number }>(() => harvestSql({ ...filters }));

  const habitatRows = $derived(
    habitats.rows.map((r) => {
      const w = wilson(r.successes, r.finished);
      return { ...r, label: codeLabel('habitat', r.habitat), ...w };
    }),
  );

  const habitatColumns = ['Culture', 'Code', 'Nids', 'Nids terminés', 'Succès', 'Taux de succès', 'Wilson bas', 'Wilson haut', "Jeunes à l'envol"];
  const habitatTable = $derived(
    habitatRows.map((r) => [r.label, r.habitat, r.nests, r.finished, r.successes, r.rate === null ? null : round(r.rate, 3), r.low === null ? null : round(r.low, 3), r.high === null ? null : round(r.high, 3), r.fledged]),
  );
  const chartOptions = $derived(habitatChart(habitatRows.map((r) => ({ label: r.label, rate: r.rate, low: r.low, high: r.high, n: r.finished }))));

  const protectionTable = $derived(
    protection.rows.map((r) => [codeLabel('habitat', r.habitat), r.protected ? 'Protégé' : "Pas d'intervention", r.nests, r.successes, percent(r.nests ? r.successes / r.nests : null), r.fledged_per_nest]),
  );
  const methodTable = $derived(
    methods.rows.map((r) => [codeLabel('protection_method', r.method), r.method, r.nests, r.successes, percent(r.nests ? r.successes / r.nests : null), r.fledged_per_nest]),
  );
  const harvestTable = $derived(
    harvest.rows.map((r) => [codeLabel('habitat', r.habitat), r.nests, r.median_days, r.harvest_before_fledging, percent(r.nests ? r.harvest_before_fledging / r.nests : null)]),
  );
</script>

<h1>Reproduction</h1>
<p class="lead">Succès de reproduction, efficacité des protections et fenêtre de risque de la moisson.</p>

<FilterBar />

{#each [habitats, protection, methods, harvest] as q, i (i)}
  {#if q.error}<p class="error" role="alert">{q.error}</p>{/if}
{/each}

<Chart
  options={chartOptions}
  testid={TID.nids.chartHabitats}
  title="Succès par culture"
  filename="sauvbusard-succes-par-culture"
/>
<DataTable
  title="Succès par culture"
  columns={habitatColumns}
  rows={habitatTable}
  testid={TID.nids.habitats}
  filename="sauvbusard-succes-par-culture"
  note="Un nid est terminé lorsqu'il a réussi ou échoué ; l'intervalle est celui de Wilson à 95 %."
/>
<DataTable
  title="Protection ou non, à culture égale"
  columns={['Culture', 'Intervention', 'Nids terminés', 'Succès', 'Taux de succès', 'Jeunes par nid']}
  rows={protectionTable}
  testid={TID.nids.protection}
  filename="sauvbusard-protection-par-culture"
  note={`Groupes d'au moins ${MIN_PROTECTION_N} nids.`}
/>
<DataTable
  title="Efficacité par méthode de protection"
  columns={['Méthode', 'Code', 'Nids terminés', 'Succès', 'Taux de succès', 'Jeunes par nid']}
  rows={methodTable}
  testid={TID.nids.methods}
  filename="sauvbusard-methodes-protection"
/>
<DataTable
  title="Fenêtre entre envol et moisson"
  columns={['Culture', 'Nids', "Médiane envol → moisson (jours)", 'Moisson avant envol', 'Part']}
  rows={harvestTable}
  testid={TID.nids.harvest}
  filename="sauvbusard-fenetre-moisson"
  note="Nids dont les dates d'envol et de moisson sont connues. Un nombre de jours négatif signifie une moisson avant l'envol."
/>
