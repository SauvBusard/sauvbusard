<script lang="ts">
  import { fieldLabel } from '../../../lib/glossary';
  import XIcon from '@lucide/svelte/icons/x';
  import { codeLabel } from '../../../lib/opendata/snapshot.svelte';
  import { departementLabel } from '../../../lib/opendata/snapshot.svelte';
  import { clearCross, scope, setCross } from '../../../lib/opendata/scope.svelte';
  import { crossKeyName } from '../../../lib/opendata/scopeUrl';
  import type { Cross } from '../../../lib/opendata/queries';

  const chips = $derived.by(() => {
    const list: { key: keyof Cross; text: string }[] = [];
    const { week, habitat, departement } = scope.cross;
    if (week) list.push({ key: 'week', text: week[0] === week[1] ? `Semaine ${week[0]}` : `Semaines ${week[0]}-${week[1]}` });
    if (habitat) list.push({ key: 'habitat', text: `${fieldLabel('habitat')} : ${codeLabel('habitat', habitat)}` });
    if (departement) list.push({ key: 'departement', text: `Département : ${departementLabel(departement)}` });
    return list;
  });
</script>

{#if chips.length}
  <div class="chips" role="group" aria-label="Filtres croisés">
    <span class="title">Filtres croisés</span>
    {#each chips as chip (chip.key)}
      <span class="chip" data-testid={`analysis.crossfilter.chip.${crossKeyName(chip.key)}`}>
        {chip.text}
        <button type="button" aria-label={`Retirer le filtre : ${chip.text}`} onclick={() => setCross(chip.key, null)}>
          <XIcon size={14} strokeWidth={2} aria-hidden="true" />
        </button>
      </span>
    {/each}
    {#if chips.length > 1}
      <button type="button" class="clear" onclick={clearCross}>Tout retirer</button>
    {/if}
  </div>
{/if}

<style>
  .chips {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: var(--space-2);
    font: var(--text-sm);
  }
  .title {
    color: var(--text-muted);
    font-weight: 500;
  }
  .chip {
    display: inline-flex;
    align-items: center;
    gap: var(--space-1);
    height: 24px;
    padding: 0 var(--space-1) 0 var(--space-2);
    border-radius: var(--radius-pill);
    background: var(--surface-selected);
    box-shadow: inset 0 0 0 1px var(--border);
    font-weight: 500;
  }
  .chip button {
    display: inline-grid;
    place-items: center;
    width: 20px;
    height: 20px;
    border: 0;
    border-radius: var(--radius-pill);
    background: transparent;
  }
  .chip button:hover {
    background: var(--pressed);
  }
  .clear {
    border: 0;
    background: none;
    color: var(--primary);
    font-weight: 500;
  }
</style>
