<script lang="ts">
  import { onMount } from 'svelte';
  import Banner from '../../lib/ui/Banner.svelte';
  import { inTerritory, loadFullReference, outsideTerritoryMessage } from '../../lib/table/reference.svelte';

  let { departement, testid }: { departement: string | null | undefined; testid: string } = $props();

  onMount(() => {
    void loadFullReference();
  });

  const outside = $derived(!!departement && !inTerritory(departement));
</script>

{#if outside}
  <Banner tone="warning" testid={testid}>
    {outsideTerritoryMessage()}. Le serveur refusera cet enregistrement : déplacez le repère à l’intérieur du territoire, ou demandez à un administrateur de l’étendre.
  </Banner>
{/if}
