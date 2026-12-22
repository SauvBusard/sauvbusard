<script lang="ts">
  let { text }: { text: string } = $props();

  const parts = $derived(
    text
      .split(/(`[^`]+`|\*\*[^*]+\*\*)/)
      .filter(Boolean)
      .map((chunk) =>
        chunk.startsWith('`') ? { kind: 'code' as const, value: chunk.slice(1, -1) } : chunk.startsWith('**') ? { kind: 'bold' as const, value: chunk.slice(2, -2) } : { kind: 'text' as const, value: chunk },
      ),
  );
</script>

{#each parts as part, i (i)}{#if part.kind === 'code'}<code>{part.value}</code>{:else if part.kind === 'bold'}<strong>{part.value}</strong>{:else}{part.value}{/if}{/each}
