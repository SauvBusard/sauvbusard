<script lang="ts">
  import ObservationBody from './ObservationBody.svelte';
  import { TID } from './testids';

  let { params }: { params: Record<string, string> } = $props();
</script>

<div data-testid={TID.screen}>
  <ObservationBody id={params.id ?? ''} layout="page" />
</div>
