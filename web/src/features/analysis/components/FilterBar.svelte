<script lang="ts">
  import RotateCcwIcon from '@lucide/svelte/icons/rotate-ccw';
  import Button from '../../../lib/ui/Button.svelte';
  import Select from '../../../lib/ui/Select.svelte';
  import { isDefaultScope, resetScope, scope, updateScope } from '../../../lib/opendata/scope.svelte';
  import { snapshot } from '../../../lib/opendata/snapshot.svelte';
  import MultiSelect from './MultiSelect.svelte';

  let { showYear = true, showSector = true }: { showYear?: boolean; showSector?: boolean } = $props();

  const catalog = $derived(snapshot.catalog);
  const departements = $derived((catalog?.departements ?? []).filter((d) => !scope.region || d.region === scope.region));
</script>

<div class="bar" role="group" aria-label="Filtres globaux">
  {#if showYear}
    <div class="year">
      <Select
        label="Saison"
        value={scope.year === null ? 'toutes' : String(scope.year)}
        options={[{ value: 'toutes', label: 'Toutes' }, ...(catalog?.years ?? []).map((y) => ({ value: String(y), label: String(y) }))]}
        onchange={(e) => updateScope({ year: e.currentTarget.value === 'toutes' ? null : Number(e.currentTarget.value) })}
        testid="filters.year"
      />
    </div>
  {/if}
  <MultiSelect
    label="Espèces"
    options={catalog?.species ?? []}
    value={scope.species}
    onchange={(species) => updateScope({ species })}
    allLabel="Toutes"
    testid="filters.species"
  />
  <Select
    label="Région"
    value={scope.region}
    options={[{ value: '', label: 'Toutes' }, ...(catalog?.regions ?? [])]}
    onchange={(e) => updateScope({ region: e.currentTarget.value })}
    testid="filters.region"
  />
  <Select
    label="Département"
    value={scope.departement}
    options={[{ value: '', label: 'Tous' }, ...departements]}
    onchange={(e) => updateScope({ departement: e.currentTarget.value })}
    testid="filters.departement"
  />
  {#if showSector && (catalog?.sectors.length ?? 0) > 0}
    <Select
      label="Secteur"
      value={scope.sector}
      options={[{ value: '', label: 'Tous' }, ...(catalog?.sectors ?? [])]}
      onchange={(e) => updateScope({ sector: e.currentTarget.value })}
      testid="filters.sector"
    />
  {/if}
  <div class="reset">
    <Button variant="quiet" size="sm" icon={RotateCcwIcon} disabled={isDefaultScope()} onclick={resetScope} testid="filters.reset">Réinitialiser</Button>
  </div>
</div>

<style>
  .bar {
    display: flex;
    flex-wrap: wrap;
    align-items: end;
    gap: var(--space-3) var(--space-4);
    padding: var(--space-3) var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface-muted);
  }
  .bar > :global(*) {
    min-width: 150px;
  }
  .year {
    min-width: 110px;
  }
  .reset {
    min-width: 0;
    margin-left: auto;
  }
</style>
