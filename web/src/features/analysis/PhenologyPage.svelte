<script lang="ts">
  import Chart from './components/Chart.svelte';
  import FilterBar from './components/FilterBar.svelte';
  import { weeklyLines, type SerieRow } from '../../lib/opendata/charts';
  import { filters } from '../../lib/opendata/filters.svelte';
  import { PHENOLOGY_LABELS, phenologyYearsSql, type PhenologyMeasure } from '../../lib/opendata/queries';
  import { TID } from './testids';
  import { liveQuery } from '../../lib/opendata/liveQuery.svelte';

  let measure = $state<PhenologyMeasure>('observations');

  const data = liveQuery<SerieRow & Record<string, string | number>>(() => phenologyYearsSql(measure, { ...filters }));
  const options = $derived(weeklyLines(data.rows as SerieRow[]));
</script>

<h1>Phénologie</h1>
<p class="lead">Courbes hebdomadaires, une par année, pour comparer les saisons.</p>

<FilterBar showYear={false} />

<div class="card row">
  <label class="field">Mesure
    <select data-testid={TID.pheno.measure} bind:value={measure}>
      {#each Object.entries(PHENOLOGY_LABELS) as [value, label] (value)}<option {value}>{label}</option>{/each}
    </select>
  </label>
</div>

{#if data.error}<p class="error" role="alert">{data.error}</p>{/if}
<Chart
  {options}
  testid={TID.pheno.chart}
  title={`${PHENOLOGY_LABELS[measure]} par semaine et par année`}
  filename={`sauvbusard-phenologie-${measure}`}
/>
