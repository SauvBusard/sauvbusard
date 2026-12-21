<script lang="ts">
  import brand from '../../styles/brand.json';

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

  const species = $derived((brand.species as Record<string, { light: string; dark: string }>)[code] ?? brand.species.unknown);
  const name = $derived(label ?? NAMES[code] ?? NAMES.unknown!);
</script>

<span class="species" data-testid={testid}>
  <span
    class="dot"
    style:--sp-light={species.light}
    style:--sp-dark={species.dark}
    role={nameless ? 'img' : undefined}
    aria-label={nameless ? name : undefined}
    aria-hidden={nameless ? undefined : true}
  ></span>
  {#if !nameless}<span class="name">{name}</span>{/if}
</span>

<style>
  .species {
    display: inline-flex;
    align-items: center;
    gap: var(--space-2);
    min-width: 0;
  }
  .dot {
    flex: none;
    width: 10px;
    height: 10px;
    border-radius: 50%;
    background: var(--sp-light);
    box-shadow: 0 0 0 1px var(--surface);
  }
  :global([data-theme='dark']) .dot {
    background: var(--sp-dark);
  }
  .name {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
</style>
