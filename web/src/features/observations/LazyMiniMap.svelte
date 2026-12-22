<script lang="ts">
  import Skeleton from '../../lib/ui/Skeleton.svelte';

  type Props = {
    lat: number;
    lon: number;
    precision?: 'exact' | 'blurred';
    kind?: 'nest' | 'observation';
    code?: string;
    gridM?: number;
    label?: string;
    height?: number;
  };

  let { height = 180, ...rest }: Props = $props();
</script>

{#await import('../../lib/map/MiniMap.svelte')}
  <Skeleton variant="block" height="{height}px" />
{:then { default: MiniMap }}
  <MiniMap {...rest} {height} />
{:catch}
  <p class="miss">Carte indisponible.</p>
{/await}

<style>
  .miss {
    margin: 0;
    color: var(--text-muted);
    font: var(--text-sm);
  }
</style>
