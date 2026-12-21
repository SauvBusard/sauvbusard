<script lang="ts">
  import type { Snippet } from 'svelte';
  import ExternalLinkIcon from '@lucide/svelte/icons/external-link';
  import Footer from './Footer.svelte';

  let {
    title,
    lead,
    canonical,
    meta,
    testid,
    children,
    aside,
  }: { title: string; lead?: string; canonical?: string; meta?: Snippet; testid?: string; children: Snippet; aside?: Snippet } = $props();
</script>

<article class="legal" data-testid={testid}>
  <header>
    <h1 tabindex="-1">{title}</h1>
    {#if lead}<p class="lead">{lead}</p>{/if}
    <div class="meta">
      {@render meta?.()}
      {#if canonical}
        <a href={canonical} target="_blank" rel="noreferrer">Texte de référence <ExternalLinkIcon size={14} strokeWidth={1.75} aria-hidden="true" /></a>
      {/if}
    </div>
  </header>
  <div class="cols">
    <div class="reading">{@render children()}</div>
    {#if aside}<aside>{@render aside()}</aside>{/if}
  </div>
</article>
<div class="foot"><Footer compact /></div>

<style>
  .legal {
    max-width: 1080px;
  }
  header {
    display: grid;
    gap: var(--space-2);
    padding-bottom: var(--space-6);
    border-bottom: 1px solid var(--border);
    margin-bottom: var(--space-6);
  }
  h1 {
    font: var(--title-lg);
  }
  .lead {
    font: var(--text-lg);
    color: var(--text-muted);
    max-width: var(--reading-width);
  }
  .meta {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: var(--space-4);
    font: var(--text-sm);
    color: var(--text-muted);
  }
  .meta a {
    display: inline-flex;
    align-items: center;
    gap: var(--space-1);
  }
  .cols {
    display: grid;
    grid-template-columns: minmax(0, 1fr) 280px;
    gap: var(--space-12);
    align-items: start;
  }
  .cols:not(:has(aside)) {
    grid-template-columns: minmax(0, 1fr);
  }
  aside {
    position: sticky;
    top: 0;
    display: grid;
    gap: var(--space-3);
    padding: var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
    font: var(--text-sm);
  }
  .foot {
    margin: var(--space-12) calc(-1 * var(--gutter)) calc(-1 * var(--space-12));
  }
  @media (max-width: 1023px) {
    .cols {
      grid-template-columns: 1fr;
    }
    aside {
      position: static;
    }
  }
</style>
