<script lang="ts">
  let { title, owner, testid }: { title: string; owner: string; testid?: string } = $props();
</script>

<section class="placeholder" data-testid={testid}>
  <h1 tabindex="-1">{title}</h1>
  <p class="muted">Écran en construction ({owner}).</p>
</section>

<style>
  .placeholder {
    display: grid;
    gap: var(--space-2);
  }
</style>
