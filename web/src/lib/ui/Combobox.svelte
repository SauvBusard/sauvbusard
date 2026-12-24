<script lang="ts">
  import ChevronDownIcon from '@lucide/svelte/icons/chevron-down';
  import Field from './Field.svelte';

  type Option = { value: string; label: string; hint?: string };

  let {
    label,
    value = $bindable(null),
    options,
    placeholder,
    required = false,
    help,
    tip,
    error,
    hideLabel = false,
    testid,
    disabled = false,
    clearable = true,
  }: {
    label: string;
    value?: string | null;
    options: Option[];
    placeholder?: string;
    required?: boolean;
    help?: string;
    tip?: string;
    error?: string | null;
    hideLabel?: boolean;
    testid?: string;
    disabled?: boolean;
    clearable?: boolean;
  } = $props();

  const id = $props.id();
  const listId = `${id}-list`;

  function normalize(text: string): string {
    return text
      .normalize('NFD')
      .replace(/\p{Diacritic}/gu, '')
      .toLowerCase();
  }

  const selectedLabel = $derived(options.find((o) => o.value === value)?.label ?? '');
  let text = $state('');
  let open = $state(false);
  let filtering = $state(false);
  let active = $state(0);

  $effect(() => {
    if (!open) text = selectedLabel;
  });

  const visible = $derived.by(() => {
    if (!filtering || !text.trim()) return options;
    const needle = normalize(text.trim());
    return options.filter((o) => normalize(o.label).includes(needle) || (o.hint ? normalize(o.hint).includes(needle) : false));
  });

  $effect(() => {
    if (open) document.getElementById(`${id}-opt-${active}`)?.scrollIntoView({ block: 'nearest' });
  });

  function choose(option: Option) {
    value = option.value;
    text = option.label;
    open = false;
    filtering = false;
  }

  function openList() {
    if (open || disabled) return;
    filtering = false;
    open = true;
    const index = visible.findIndex((o) => o.value === value);
    active = index >= 0 ? index : 0;
  }

  function oninput(event: Event & { currentTarget: HTMLInputElement }) {
    text = event.currentTarget.value;
    filtering = true;
    open = true;
    active = 0;
  }

  function onkeydown(event: KeyboardEvent) {
    const last = visible.length - 1;
    switch (event.key) {
      case 'ArrowDown':
        event.preventDefault();
        if (!open) openList();
        else active = Math.min(active + 1, last);
        break;
      case 'ArrowUp':
        event.preventDefault();
        if (!open) openList();
        else active = Math.max(active - 1, 0);
        break;
      case 'Home':
        if (open) {
          event.preventDefault();
          active = 0;
        }
        break;
      case 'End':
        if (open) {
          event.preventDefault();
          active = Math.max(last, 0);
        }
        break;
      case 'Enter':
        if (open) {
          event.preventDefault();
          const option = visible[active];
          if (option) choose(option);
        }
        break;
      case 'Escape':
        if (open) {
          event.preventDefault();
          event.stopPropagation();
          open = false;
          filtering = false;
          text = selectedLabel;
        }
        break;
    }
  }

  function onblur() {
    open = false;
    filtering = false;
    if (!text.trim() && clearable) value = null;
    text = options.find((o) => o.value === value)?.label ?? '';
  }
</script>

<Field {id} {label} {tip} {required} {help} {error} {hideLabel} {testid}>
  {#snippet children({ describedby, invalid })}
    <div class="control">
      <input
        {id}
        type="text"
        role="combobox"
        autocomplete="off"
        spellcheck="false"
        aria-expanded={open}
        aria-controls={open && visible.length ? listId : undefined}
        aria-autocomplete="list"
        aria-activedescendant={open && visible.length ? `${id}-opt-${active}` : undefined}
        aria-describedby={describedby}
        aria-invalid={invalid || undefined}
        aria-required={required || undefined}
        {placeholder}
        {disabled}
        value={text}
        data-testid={testid}
        {oninput}
        {onkeydown}
        {onblur}
        onfocus={(e) => e.currentTarget.select()}
        onclick={openList}
      />
      <span class="chevron"><ChevronDownIcon size={16} strokeWidth={1.75} aria-hidden="true" /></span>
      {#if open}
        {#if visible.length}
          <ul id={listId} class="popup" role="listbox" aria-label={label}>
            {#each visible as option, i (option.value)}
              <li
                id="{id}-opt-{i}"
                data-testid={testid ? `${testid}.option.${option.value}` : undefined}
                role="option"
                aria-selected={option.value === value}
                class={{ active: i === active, selected: option.value === value }}
                onmousedown={(e) => {
                  e.preventDefault();
                  choose(option);
                }}
                onmousemove={() => (active = i)}
              >
                <span class="opt-label">{option.label}</span>
                {#if option.hint}<span class="hint">{option.hint}</span>{/if}
              </li>
            {/each}
          </ul>
        {:else}
          <div class="popup empty" role="status">Aucun résultat</div>
        {/if}
      {/if}
    </div>
  {/snippet}
</Field>

<style>
  .control {
    position: relative;
  }
  input {
    width: 100%;
    height: var(--control-h);
    padding: 0 28px 0 var(--space-2);
    border: 1px solid var(--control-border);
    border-radius: var(--radius-control);
    background: var(--surface);
    color: var(--text);
    font: var(--text-md);
    text-overflow: ellipsis;
    transition: border-color var(--dur-fast) var(--ease);
  }
  input::placeholder {
    color: var(--text-muted);
    opacity: 0.8;
  }
  input:hover:not(:disabled) {
    border-color: var(--text-muted);
  }
  input:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 0;
    border-color: var(--focus);
  }
  input[aria-invalid='true'] {
    border-color: var(--danger);
  }
  input:disabled {
    background: var(--surface-muted);
    color: var(--text-disabled);
    border-color: var(--border);
  }
  .chevron {
    position: absolute;
    right: var(--space-2);
    top: calc(var(--control-h) / 2);
    display: flex;
    transform: translateY(-50%);
    color: var(--text-muted);
    pointer-events: none;
  }
  .popup {
    position: absolute;
    z-index: 20;
    top: calc(var(--control-h) + 2px);
    left: 0;
    right: 0;
    max-height: 240px;
    margin: 0;
    padding: var(--space-1) 0;
    overflow-y: auto;
    list-style: none;
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    background: var(--surface-raised);
    box-shadow: var(--shadow-2);
  }
  li {
    display: flex;
    align-items: baseline;
    justify-content: space-between;
    gap: var(--space-2);
    padding: 5px var(--space-2);
    font: var(--text-md);
    cursor: pointer;
  }
  li.active {
    background: var(--hover);
  }
  li.selected {
    background: var(--surface-selected);
    font-weight: 500;
  }
  .hint {
    flex: none;
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .empty {
    padding: var(--space-2);
    font: var(--text-md);
    color: var(--text-muted);
  }
</style>
