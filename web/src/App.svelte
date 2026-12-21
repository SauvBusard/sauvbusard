<script lang="ts">
  import { onMount } from 'svelte';
  import { router, installRouter } from './app/router.svelte';
  import RouteView from './app/RouteView.svelte';
  import { manager } from './lib/session/index.svelte';

  onMount(() => {
    const uninstall = installRouter();
    void manager.resume();
    return uninstall;
  });
</script>

<RouteView match={router.match} />
