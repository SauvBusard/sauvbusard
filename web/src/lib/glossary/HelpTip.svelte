<script lang="ts">
  import CircleQuestionMarkIcon from '@lucide/svelte/icons/circle-question-mark';
  import Popover from '../ui/Popover.svelte';
  import { fieldEntry, fieldId, listEntries, listOfField } from './index';
  import { TID } from './testids';

  const glossaryHref = `${import.meta.env.BASE_URL.replace(/\/$/, '')}/glossaire`;

  let { field: source }: { field: string } = $props();

  const field = $derived(source.split('#')[0]!);
  const scope = $derived(source.split('#')[1]);

  let open = $state(false);
  const id = $derived(fieldId(field));
  const entry = $derived(fieldEntry(field));
  const options = $derived.by(() => {
    const list = listOfField(field);
    return list ? listEntries(list) : [];
  });
</script>

{#if id && entry}
  <Popover bind:open fixed label={`Aide : ${entry.label}`} testid={TID.popover}>
    {#snippet trigger({ toggle, expanded, controls })}
      <button type="button" class="tip" aria-label={`Aide : ${entry.label}`} aria-haspopup="dialog" aria-expanded={expanded} aria-controls={controls} data-testid={scope ? `${TID.help(id)}.${scope}` : TID.help(id)} onclick={toggle}>
        <CircleQuestionMarkIcon size={14} strokeWidth={2} aria-hidden="true" />
      </button>
    {/snippet}
    {#snippet children({ close })}
      <div class="body">
        <p class="help">{entry.help}</p>
        {#if options.length}
          <ul class="options">
            {#each options as { code, entry: option } (code)}
              <li>
                <span class="name">{option.label}{#if option.code}<small class="code">{option.code}</small>{/if}</span>
                {#if option.help}<span class="text">{option.help}</span>{/if}
              </li>
            {/each}
          </ul>
        {/if}
        <a class="more" href={glossaryHref} data-testid={TID.popoverOpen} onclick={() => close()}>Voir le glossaire</a>
      </div>
    {/snippet}
  </Popover>
{/if}

<style>
  .tip {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    width: 24px;
    height: 24px;
    padding: 0;
    border: 0;
    border-radius: 50%;
    background: transparent;
    color: var(--text-muted);
    cursor: pointer;
    transition:
      background-color var(--dur-fast) var(--ease),
      color var(--dur-fast) var(--ease);
  }
  .tip:hover,
  .tip[aria-expanded='true'] {
    background: var(--hover);
    color: var(--text);
  }
  .tip:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 1px;
  }
  .body {
    display: grid;
    gap: var(--space-2);
    max-width: min(340px, calc(100vw - 48px));
    max-height: min(60vh, 420px);
    padding: var(--space-2);
    overflow-y: auto;
    font: var(--text-sm);
    color: var(--text);
    white-space: normal;
    text-align: start;
  }
  .help {
    margin: 0;
  }
  .options {
    display: grid;
    gap: var(--space-2);
    margin: 0;
    padding: var(--space-2) 0 0;
    list-style: none;
    border-top: 1px solid var(--border);
  }
  li {
    display: grid;
    gap: 2px;
  }
  .name {
    font-weight: 600;
  }
  .code {
    margin-inline-start: var(--space-1);
    font: var(--text-xs);
    font-weight: 400;
    color: var(--text-muted);
  }
  .text {
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .more {
    justify-self: start;
    color: var(--primary);
    font-weight: 500;
  }
</style>
