<script lang="ts">
  import type { Snippet } from 'svelte';

  let { children }: { children: Snippet } = $props();
</script>

<div class="screen">{@render children()}</div>

<style>
  .screen {
    padding: var(--space-6) var(--gutter) var(--space-12);
  }
</style>
