<script lang="ts">
  let { kind, id, owner, testid }: { kind: string; id: string; owner: string; testid?: string } = $props();
</script>

<div class="placeholder" data-testid={testid}>
  <p class="muted">Fiche {kind} <code>{id}</code> : contenu à venir ({owner}).</p>
</div>

<style>
  .placeholder {
    padding: var(--space-4);
  }
</style>
