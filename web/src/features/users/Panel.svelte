<script lang="ts">
  import ProfileBody from './ProfileBody.svelte';
  import { TID } from './testids';

  let { id }: { id: string } = $props();
</script>

<div data-testid={TID.panel}>
  <ProfileBody {id} layout="panel" />
</div>
