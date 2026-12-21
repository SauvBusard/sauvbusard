<script lang="ts">
  import PanelPlaceholder from '../../lib/ui/PanelPlaceholder.svelte';

  let { id }: { id: string } = $props();
</script>

<PanelPlaceholder kind="observation" {id} owner="T63" testid="panel.obs" />
