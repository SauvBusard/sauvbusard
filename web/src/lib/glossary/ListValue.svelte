<script lang="ts">
  import { listEntry, type ListId } from './index';

  let { list, code }: { list: ListId; code: string | null | undefined } = $props();

  const entry = $derived(listEntry(list, code));
</script>

{#if code}{entry?.label ?? code}{#if entry?.code}<small class="code">{' · '}{entry.code}</small>{/if}{:else}–{/if}

<style>
  .code {
    color: var(--text-muted);
    font: var(--text-xs);
  }
</style>
