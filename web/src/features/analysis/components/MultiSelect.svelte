<script lang="ts">
  import ChevronDownIcon from '@lucide/svelte/icons/chevron-down';
  import Checkbox from '../../../lib/ui/Checkbox.svelte';
  import Popover from '../../../lib/ui/Popover.svelte';

  let {
    label,
    options,
    value = [],
    onchange,
    allLabel = 'Toutes',
    testid,
  }: {
    label: string;
    options: { value: string; label: string }[];
    value?: string[];
    onchange: (next: string[]) => void;
    allLabel?: string;
    testid: string;
  } = $props();

  let open = $state(false);
  const id = $props.id();

  const summary = $derived.by(() => {
    if (value.length === 0) return allLabel;
    if (value.length === 1) return options.find((o) => o.value === value[0])?.label ?? value[0]!;
    return `${value.length} espèces`;
  });

  function toggle(code: string, on: boolean) {
    const set = new Set(value);
    if (on) set.add(code);
    else set.delete(code);
    onchange(options.map((o) => o.value).filter((v) => set.has(v)));
  }
</script>

<div class="field">
  <span class="label" id="{id}-label">{label}</span>
  <Popover bind:open {label} width={260} testid={`${testid}.popover`}>
    {#snippet trigger({ toggle: tog, expanded, controls })}
      <button type="button" class="trigger" aria-haspopup="dialog" aria-expanded={expanded} aria-controls={controls} aria-labelledby="{id}-label {id}-value" onclick={tog} data-testid={testid}>
        <span class="value" id="{id}-value">{summary}</span>
        <ChevronDownIcon size={16} strokeWidth={1.75} aria-hidden="true" />
      </button>
    {/snippet}
    {#snippet children({ close })}
      <ul class="list">
        {#each options as o (o.value)}
          <li>
            <Checkbox label={o.label} checked={value.includes(o.value)} onchange={(e) => toggle(o.value, e.currentTarget.checked)} testid={`${testid}.option.${o.value}`} />
          </li>
        {/each}
      </ul>
      <div class="foot">
        <button type="button" class="link" onclick={() => onchange([])} disabled={value.length === 0}>Tout effacer</button>
        <button type="button" class="link" onclick={close}>Fermer</button>
      </div>
    {/snippet}
  </Popover>
</div>

<style>
  .field {
    display: grid;
    gap: var(--space-1);
    min-width: 0;
  }
  .label {
    font: var(--text-sm);
    font-weight: 500;
  }
  .trigger {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: var(--space-2);
    width: 100%;
    min-width: 150px;
    height: var(--control-h);
    padding: 0 var(--space-2);
    border: 1px solid var(--control-border);
    border-radius: var(--radius-control);
    background: var(--surface);
    font: var(--text-md);
    text-align: left;
  }
  .trigger:hover {
    border-color: var(--text-muted);
  }
  .value {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .trigger :global(svg) {
    flex: none;
    color: var(--text-muted);
  }
  .list {
    display: grid;
    gap: var(--space-1);
    margin: 0;
    padding: var(--space-2);
    list-style: none;
  }
  .foot {
    display: flex;
    justify-content: space-between;
    padding: var(--space-1) var(--space-2) var(--space-2);
    border-top: 1px solid var(--border);
  }
  .link {
    border: 0;
    background: none;
    color: var(--primary);
    font: var(--text-sm);
    font-weight: 500;
    padding: var(--space-1) 0;
  }
  .link:disabled {
    color: var(--text-disabled);
  }
</style>
