<script lang="ts">
  import ProfileBody from './ProfileBody.svelte';
  import { TID } from './testids';

  let { params }: { params: Record<string, string> } = $props();
</script>

<div data-testid={TID.screen}>
  <ProfileBody id={params.id ?? ''} layout="page" />
</div>
