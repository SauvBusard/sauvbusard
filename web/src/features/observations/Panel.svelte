<script lang="ts">
  import ObservationBody from './ObservationBody.svelte';
  import { TID } from './testids';

  let { id }: { id: string } = $props();
</script>

<div class="host" data-testid={TID.panel}>
  <ObservationBody {id} layout="panel" />
</div>

<style>
  .host {
    min-height: 100%;
  }
</style>
