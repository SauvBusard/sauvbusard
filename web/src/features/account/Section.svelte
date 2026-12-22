<script lang="ts">
  import type { Snippet } from 'svelte';

  let { title, description, tone = 'default', testid, children, aside }: { title: string; description?: string; tone?: 'default' | 'danger'; testid?: string; children: Snippet; aside?: Snippet } = $props();
</script>

<section class={['section', tone]} data-testid={testid}>
  <div class="head">
    <div>
      <h2>{title}</h2>
      {#if description}<p class="muted">{description}</p>{/if}
    </div>
    {#if aside}<div class="aside">{@render aside()}</div>{/if}
  </div>
  <div class="body">{@render children()}</div>
</section>

<style>
  .section {
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
  }
  .section.danger {
    border-color: color-mix(in srgb, var(--danger) 45%, var(--border));
  }
  .head {
    display: flex;
    align-items: start;
    justify-content: space-between;
    gap: var(--space-4);
    padding: var(--space-3) var(--space-4);
    border-bottom: 1px solid var(--border);
  }
  .danger h2 {
    color: var(--danger);
  }
  .muted {
    margin-top: 2px;
    font: var(--text-sm);
  }
  .body {
    display: grid;
    gap: var(--space-4);
    padding: var(--space-4);
  }
</style>
