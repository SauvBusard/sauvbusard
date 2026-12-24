<script lang="ts">
  import MarkerIcon from '../map/MarkerIcon.svelte';

  const NAMES: Record<string, string> = {
    pygargus: 'Busard cendré',
    cyaneus: 'Busard Saint-Martin',
    aeruginosus: 'Busard des roseaux',
    macrourus: 'Busard pâle',
    maillardi: 'Busard de Maillard',
    unknown: 'Indéterminé',
  };

  let {
    code,
    label,
    nameless = false,
    testid,
  }: {
    code: string;
    label?: string;
    nameless?: boolean;
    testid?: string;
  } = $props();

  const name = $derived(label ?? NAMES[code] ?? NAMES.unknown!);
</script>

<span class="species" data-testid={testid}>
  <span class="icon" role={nameless ? 'img' : undefined} aria-label={nameless ? name : undefined} aria-hidden={nameless ? undefined : true}>
    <MarkerIcon kind="observation" {code} size={24} />
  </span>
  {#if !nameless}<span class="name">{name}</span>{/if}
</span>

<style>
  .species {
    display: inline-flex;
    align-items: center;
    gap: var(--space-2);
    min-width: 0;
  }
  .icon {
    display: inline-flex;
    flex: none;
  }
  .name {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
</style>
