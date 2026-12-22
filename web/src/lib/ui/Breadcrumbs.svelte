<script lang="ts">
  import ChevronRightIcon from '@lucide/svelte/icons/chevron-right';

  let { crumbs, hrefFor = (p: string) => p, testid }: { crumbs: { label: string; path?: string }[]; hrefFor?: (path: string) => string; testid?: string } =
    $props();
</script>

<nav class="crumbs" aria-label="Fil d’Ariane" data-testid={testid}>
  <ol>
    {#each crumbs as crumb, i (i)}
      <li>
        {#if i > 0}<ChevronRightIcon size={14} strokeWidth={1.75} aria-hidden="true" />{/if}
        {#if i === crumbs.length - 1}
          <span aria-current="page" class="current">{crumb.label}</span>
        {:else if crumb.path}
          <a href={hrefFor(crumb.path)}>{crumb.label}</a>
        {:else}
          <span>{crumb.label}</span>
        {/if}
      </li>
    {/each}
  </ol>
</nav>

<style>
  ol {
    display: flex;
    align-items: center;
    min-width: 0;
    margin: 0;
    padding: 0;
    list-style: none;
    font: var(--text-md);
    color: var(--text-muted);
  }
  li {
    display: inline-flex;
    align-items: center;
    gap: var(--space-1);
    min-width: 0;
    white-space: nowrap;
  }
  li + li {
    margin-left: var(--space-1);
  }
  li :global(svg) {
    flex: none;
    opacity: 0.7;
  }
  a {
    color: var(--text-muted);
    text-decoration: none;
    border-radius: 2px;
  }
  a:hover {
    color: var(--text);
    text-decoration: underline;
  }
  .current {
    color: var(--text);
    font-weight: 600;
    overflow: hidden;
    text-overflow: ellipsis;
  }
</style>
