<script lang="ts">
  import SearchIcon from '@lucide/svelte/icons/search';
  import { glossaryItems, groupItems, searchGlossary } from '../../lib/glossary';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import PageHeader from '../../lib/ui/PageHeader.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import { TID } from './testids';

  const items = glossaryItems();
  let query = $state('');
  const groups = $derived(groupItems(searchGlossary(items, query)));
</script>

<div class="page" data-testid={TID.screen}>
  <PageHeader title="Glossaire" lead="Les mots et les codes des fiches de nid, expliqués simplement. Le code national, utilisé par les experts, est indiqué en petit." />
  <div class="search">
    <TextField label="Rechercher un mot" bind:value={query} type="search" icon={SearchIcon} placeholder="taquet, CPL, jalon…" autocomplete="off" testid={TID.search} />
  </div>
  {#each groups as g (g.group)}
    <section aria-labelledby="g-{g.group}">
      <h2 id="g-{g.group}">{g.title}</h2>
      <dl>
        {#each g.items as item (item.id)}
          <div class="entry" data-testid={TID.entry(item.id)}>
            <dt>{item.label}{#if item.code}<small class="code">{item.code}</small>{/if}</dt>
            {#if item.help}<dd>{item.help}</dd>{/if}
          </div>
        {/each}
      </dl>
    </section>
  {:else}
    <EmptyState title="Aucun mot ne correspond" text="Essayez un autre terme, sans accent si besoin." testid={TID.empty} />
  {/each}
</div>

<style>
  .page {
    display: grid;
    gap: var(--space-4);
    max-width: 860px;
  }
  .search {
    max-width: 420px;
  }
  section {
    display: grid;
    gap: var(--space-2);
  }
  h2 {
    margin: 0;
    padding-bottom: var(--space-1);
    border-bottom: 1px solid var(--border);
    font: var(--title-sm);
  }
  dl {
    display: grid;
    gap: var(--space-3);
    margin: 0;
  }
  .entry {
    display: grid;
    gap: 2px;
  }
  dt {
    font-weight: 600;
  }
  dd {
    margin: 0;
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .code {
    margin-inline-start: var(--space-2);
    padding: 0 var(--space-1);
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    font: var(--text-xs);
    font-weight: 400;
    color: var(--text-muted);
  }
</style>
