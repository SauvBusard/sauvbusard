<script lang="ts">
  import PanelPlaceholder from '../../lib/ui/PanelPlaceholder.svelte';

  let { id }: { id: string } = $props();
</script>

<PanelPlaceholder kind="user" {id} owner="T63" testid="user.panel" />
