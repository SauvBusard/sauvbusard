<script lang="ts">
  import BookOpenIcon from '@lucide/svelte/icons/book-open';
  import ChevronDownIcon from '@lucide/svelte/icons/chevron-down';
  import ChevronRightIcon from '@lucide/svelte/icons/chevron-right';
  import SearchIcon from '@lucide/svelte/icons/search';
  import { formatInt } from '../../lib/ui/format';
  import type { TableInfo } from '../../lib/opendata/sqlTools';
  import { LOCAL_TABLE } from '../../lib/opendata/sqlTools';
  import { href } from '../../app/router.svelte';
  import { describeColumn, describeTable } from './describe';
  import { TID } from './testids';

  let { tables, oninsert }: { tables: TableInfo[]; oninsert: (text: string) => void } = $props();

  let filter = $state('');
  let open = $state<Record<string, boolean>>({});

  const needle = $derived(filter.trim().toLowerCase());
  const shown = $derived(
    tables
      .map((t) => ({ ...t, columns: needle && !t.name.toLowerCase().includes(needle) ? t.columns.filter((c) => c.name.toLowerCase().includes(needle)) : t.columns }))
      .filter((t) => !needle || t.name.toLowerCase().includes(needle) || t.columns.length > 0),
  );
</script>

<nav class="schema" aria-label="Schéma des tables" data-testid={TID.sql.schema}>
  <div class="search">
    <SearchIcon size={14} aria-hidden="true" />
    <input type="search" placeholder="Filtrer le schéma" aria-label="Filtrer le schéma" bind:value={filter} />
  </div>
  <ul class="tables">
    {#each shown as table (table.name)}
      {const expanded = $derived(needle ? true : (open[table.name] ?? false))}
      <li>
        <div class="table-row">
          <button
            type="button"
            class="toggle"
            aria-expanded={expanded}
            data-testid={TID.sql.schemaTable(table.name)}
            onclick={() => (open[table.name] = !expanded)}
          >
            {#if expanded}<ChevronDownIcon size={14} aria-hidden="true" />{:else}<ChevronRightIcon size={14} aria-hidden="true" />{/if}
            <span class="label">
              <span class={['name', { local: table.name === LOCAL_TABLE }]}>{table.name}</span>
              {#if describeTable(table.name)}<span class="gloss" data-testid={TID.sql.schemaGloss(table.name)}>{describeTable(table.name)}</span>{/if}
            </span>
            {#if table.rows !== null}<span class="count tnum">{formatInt(table.rows)}</span>{/if}
          </button>
          <button type="button" class="insert" aria-label={`Insérer ${table.name}`} title={`Insérer ${table.name}`} onclick={() => oninsert(table.name)}>+</button>
        </div>
        {#if expanded}
          <ul class="columns">
            {#each table.columns as column (column.name)}
              {const description = $derived(describeColumn(table.name, column.name))}
              <li>
                <button
                  type="button"
                  class="column"
                  title={description ? `${column.name} : ${description}` : column.name}
                  data-testid={TID.sql.schemaColumn(table.name, column.name)}
                  onclick={() => oninsert(column.name)}
                >
                  <span class="cname">{column.name}</span>
                  <span class="ctype">{column.type}</span>
                </button>
              </li>
            {/each}
          </ul>
        {/if}
      </li>
    {:else}
      <li class="none">Aucun résultat</li>
    {/each}
  </ul>
  <a class="dictionary" href={href('/donnees/dictionnaire')}><BookOpenIcon size={14} aria-hidden="true" />Dictionnaire</a>
</nav>

<style>
  .schema {
    display: flex;
    flex-direction: column;
    min-height: 0;
    height: 100%;
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
  }
  .search {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    padding: 0 var(--space-3);
    height: 36px;
    border-bottom: 1px solid var(--border);
    color: var(--text-muted);
    flex: none;
  }
  .search input {
    flex: 1;
    min-width: 0;
    border: 0;
    background: transparent;
    font: var(--text-sm);
    color: var(--text);
    outline-offset: 4px;
  }
  ul {
    list-style: none;
    margin: 0;
    padding: 0;
  }
  .tables {
    flex: 1;
    overflow: auto;
    padding: var(--space-1) 0;
  }
  .table-row {
    display: flex;
    align-items: center;
  }
  .toggle {
    display: flex;
    flex: 1;
    min-width: 0;
    align-items: center;
    gap: var(--space-1);
    min-height: 28px;
    padding: var(--space-0_5) var(--space-2);
    border: 0;
    background: transparent;
    font: var(--text-sm);
    font-weight: 600;
    text-align: left;
    color: var(--text);
  }
  .toggle:hover,
  .column:hover,
  .insert:hover {
    background: var(--hover);
  }
  .label {
    flex: 1;
    min-width: 0;
    display: grid;
  }
  .gloss {
    font: var(--text-xs);
    font-weight: 400;
    color: var(--text-muted);
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .name {
    flex: 1;
    overflow: hidden;
    text-overflow: ellipsis;
    font-family: var(--font-mono);
    font-size: 12px;
    font-weight: 500;
  }
  .local {
    color: var(--warning);
  }
  .count {
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .insert {
    width: 24px;
    height: 24px;
    margin-right: var(--space-1);
    border: 0;
    border-radius: var(--radius-control);
    background: transparent;
    color: var(--text-muted);
    font-size: 16px;
    line-height: 1;
  }
  .columns {
    padding-bottom: var(--space-1);
  }
  .column {
    display: flex;
    width: 100%;
    align-items: baseline;
    justify-content: space-between;
    gap: var(--space-2);
    height: 24px;
    padding: 0 var(--space-3) 0 28px;
    border: 0;
    background: transparent;
    text-align: left;
  }
  .cname {
    overflow: hidden;
    text-overflow: ellipsis;
    font-family: var(--font-mono);
    font-size: 12px;
  }
  .ctype {
    flex: none;
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .none {
    padding: var(--space-3);
    font: var(--text-sm);
    color: var(--text-muted);
  }
  .dictionary {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    height: 36px;
    padding: 0 var(--space-3);
    border-top: 1px solid var(--border);
    font: var(--text-sm);
    flex: none;
  }
</style>
