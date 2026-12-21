<script lang="ts">
  import PanelPlaceholder from '../../lib/ui/PanelPlaceholder.svelte';

  let { id }: { id: string } = $props();
</script>

<PanelPlaceholder kind="media" {id} owner="T64" testid="library.panel" />
