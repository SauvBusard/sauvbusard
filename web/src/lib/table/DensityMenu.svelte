<script lang="ts">
  import RowsIcon from '@lucide/svelte/icons/rows-3';
  import Button from '../ui/Button.svelte';
  import Menu, { type MenuItem } from '../ui/Menu.svelte';
  import { GRID } from './testids';
  import type { Density } from './types';

  let { density, ondensity }: { density: Density; ondensity: (next: Density) => void } = $props();

  const LABELS: Record<Density, string> = { compact: 'Compacte', standard: 'Standard', comfortable: 'Confortable' };
  const items = $derived<MenuItem[]>(
    (['compact', 'standard', 'comfortable'] as Density[]).map((d) => ({ id: d, label: LABELS[d], checked: density === d, testid: GRID.densityOption(d), onselect: () => ondensity(d) })),
  );
</script>

<Menu {items} label="Densité" align="start" side="top">
  {#snippet trigger({ props })}
    <Button size="sm" variant="quiet" icon={RowsIcon} testid={GRID.density} {...props}>Densité</Button>
  {/snippet}
</Menu>
