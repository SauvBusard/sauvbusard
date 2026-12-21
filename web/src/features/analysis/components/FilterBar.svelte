<script lang="ts">
  import { filters, setDepartement, setRegion } from '../../../lib/opendata/filters.svelte';
  import { snapshot } from '../../../lib/opendata/snapshot.svelte';
  import { TID } from '../testids';

  let { showYear = true }: { showYear?: boolean } = $props();

  const catalog = $derived(snapshot.catalog);
  const departements = $derived(
    (catalog?.departements ?? []).filter((d) => !filters.region || d.region === filters.region),
  );

  function onYear(event: Event) {
    const v = (event.currentTarget as HTMLSelectElement).value;
    filters.year = v === '' ? null : Number(v);
  }
</script>

<div class="card row" role="group" aria-label="Filtres">
  {#if showYear}
    <label class="field">Année
      <select data-testid={TID.dash.filterYear} value={filters.year === null ? '' : String(filters.year)} onchange={onYear}>
        <option value="">Toutes</option>
        {#each catalog?.years ?? [] as y (y)}<option value={String(y)}>{y}</option>{/each}
      </select>
    </label>
  {/if}
  <label class="field">Espèce
    <select data-testid={TID.dash.filterSpecies} bind:value={filters.species}>
      <option value="">Toutes</option>
      {#each catalog?.species ?? [] as s (s.value)}<option value={s.value}>{s.label}</option>{/each}
    </select>
  </label>
  <label class="field">Région
    <select data-testid={TID.dash.filterRegion} value={filters.region} onchange={(e) => setRegion(e.currentTarget.value)}>
      <option value="">Toutes</option>
      {#each catalog?.regions ?? [] as r (r.value)}<option value={r.value}>{r.label}</option>{/each}
    </select>
  </label>
  <label class="field">Département
    <select data-testid={TID.dash.filterDepartement} value={filters.departement} onchange={(e) => setDepartement(e.currentTarget.value)}>
      <option value="">Tous</option>
      {#each departements as d (d.value)}<option value={d.value}>{d.label}</option>{/each}
    </select>
  </label>
</div>
