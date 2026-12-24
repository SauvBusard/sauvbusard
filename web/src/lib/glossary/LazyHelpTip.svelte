<script lang="ts">
  let { field }: { field: string } = $props();
</script>

{#await import('./HelpTip.svelte') then { default: HelpTip }}
  <HelpTip {field} />
{/await}
