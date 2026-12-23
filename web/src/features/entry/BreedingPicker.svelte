<script lang="ts">
  import { breedingGroups } from '../../lib/glossary';
  import Field from '../../lib/ui/Field.svelte';

  let {
    label,
    value = $bindable(null),
    required = false,
    error,
    testid,
  }: {
    label: string;
    value?: string | null;
    required?: boolean;
    error?: string | null;
    testid?: string;
  } = $props();

  const id = $props.id();
  const groups = breedingGroups();
</script>

<Field {id} {label} {required} {error} {testid}>
  {#snippet children({ describedby, invalid })}
    <div {id} class={['picker', { invalid }]} role="radiogroup" aria-label={label} aria-describedby={describedby} aria-required={required || undefined} aria-invalid={invalid || undefined} data-testid={testid}>
      {#each groups as group (group.id)}
        <div class="group" role="group" aria-label={group.label}>
          <p class="title">{group.label}</p>
          {#each group.items as item (item.code)}
            <label class={['row', { selected: value === String(item.code) }]}>
              <input type="radio" name={id} value={String(item.code)} bind:group={value} data-testid={testid ? `${testid}.option.${item.code}` : undefined} />
              <span class="text">
                <span class="name">{item.label}</span>
                <span class="desc">{item.help}</span>
              </span>
              <span class="num tnum" aria-label="indice {item.code}">{item.code}</span>
            </label>
          {/each}
        </div>
      {/each}
    </div>
  {/snippet}
</Field>

<style>
  .picker {
    display: grid;
    gap: var(--space-3);
  }
  .group {
    display: grid;
    gap: 2px;
  }
  .title {
    margin: 0 0 2px;
    font: var(--text-xs);
    font-weight: 600;
    letter-spacing: 0.04em;
    text-transform: uppercase;
    color: var(--text-muted);
  }
  .row {
    display: grid;
    grid-template-columns: 16px minmax(0, 1fr) auto;
    align-items: start;
    gap: var(--space-2);
    padding: var(--space-2);
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    background: var(--surface);
    cursor: pointer;
  }
  .row:hover {
    background: var(--hover);
  }
  .row.selected {
    border-color: var(--primary-fill);
    background: var(--surface-selected);
    box-shadow: inset 3px 0 0 var(--primary-fill);
  }
  .row:has(input:focus-visible) {
    outline: 2px solid var(--focus);
    outline-offset: 1px;
  }
  input {
    margin: 2px 0 0;
    accent-color: var(--primary);
  }
  .text {
    display: grid;
    gap: 1px;
    min-width: 0;
  }
  .name {
    font: var(--text-md);
    font-weight: 500;
    color: var(--text);
  }
  .desc {
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .num {
    min-width: 20px;
    padding: 0 6px;
    border: 1px solid var(--border);
    border-radius: var(--radius-pill);
    font: var(--text-xs);
    text-align: center;
    color: var(--text-muted);
  }
  .invalid .row {
    border-color: var(--danger);
  }
</style>
