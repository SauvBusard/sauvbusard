<script lang="ts">
  import type { Snippet } from 'svelte';
  import XIcon from '@lucide/svelte/icons/x';
  import IconButton from './IconButton.svelte';
  import { enterModal } from './toasts.svelte';

  let {
    open = $bindable(false),
    title,
    description,
    width = 480,
    busy = false,
    closable = true,
    testid,
    onclose,
    children,
    footer,
    header,
    placement = 'center',
  }: {
    open?: boolean;
    title: string;
    description?: string;
    width?: number;
    busy?: boolean;
    closable?: boolean;
    testid?: string;
    onclose?: () => void;
    children?: Snippet;
    footer?: Snippet;
    header?: Snippet;
    placement?: 'center' | 'top';
  } = $props();

  const id = $props.id();
  let dialog = $state<HTMLDialogElement>();
  let opener: Element | null = null;

  $effect(() => {
    if (!dialog) return;
    if (open && !dialog.open) {
      opener = document.activeElement;
      dialog.showModal();
      leaveModal = enterModal(dialog);
      const target = dialog.querySelector<HTMLElement>('[data-autofocus]') ?? dialog.querySelector<HTMLElement>('h2');
      target?.focus();
    } else if (!open && dialog.open) {
      dialog.close();
    }
  });

  let leaveModal: (() => void) | null = null;

  $effect(() => () => leaveModal?.());

  function finish() {
    leaveModal?.();
    leaveModal = null;
    open = false;
    onclose?.();
    if (opener instanceof HTMLElement && opener.isConnected) opener.focus();
    opener = null;
  }

  function oncancel(event: Event) {
    event.preventDefault();
    if (!busy && closable) close();
  }

  export function close() {
    dialog?.close();
  }
</script>

<dialog
  bind:this={dialog}
  class={['dialog', placement]}
  style:--dialog-width="{width}px"
  aria-labelledby="{id}-title"
  aria-describedby={description ? `${id}-desc` : undefined}
  data-testid={testid}
  {oncancel}
  onclose={finish}
>
  <header>
    <div class="titles">
      <h2 id="{id}-title" tabindex="-1">{title}</h2>
      {#if description}<p id="{id}-desc" class="desc">{description}</p>{/if}
    </div>
    {@render header?.()}
    {#if closable}
      <IconButton icon={XIcon} label="Fermer" shortcut="Escape" size="sm" disabled={busy} onclick={close} tooltip="left" />
    {/if}
  </header>
  {#if children}<div class="body">{@render children()}</div>{/if}
  {#if footer}<footer>{@render footer()}</footer>{/if}
</dialog>

<style>
  .dialog {
    width: min(var(--dialog-width), calc(100vw - 32px));
    max-height: calc(100vh - 64px);
    padding: 0;
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface-raised);
    color: var(--text);
    box-shadow: var(--shadow-3);
    overflow: hidden;
    flex-direction: column;
  }
  .dialog[open] {
    display: flex;
    animation: enter var(--dur-dialog) var(--ease);
  }
  .top {
    margin-top: 12vh;
  }
  .dialog::backdrop {
    background: var(--scrim);
  }
  header {
    display: flex;
    align-items: flex-start;
    gap: var(--space-3);
    padding: var(--space-4) var(--space-4) var(--space-3) var(--space-6);
  }
  .titles {
    flex: 1;
    display: grid;
    gap: var(--space-1);
    padding-top: var(--space-1);
  }
  h2 {
    font: var(--title-sm);
  }
  .desc {
    color: var(--text-muted);
  }
  .body {
    padding: 0 var(--space-6) var(--space-4);
    overflow: auto;
  }
  footer {
    display: flex;
    justify-content: flex-end;
    gap: var(--space-2);
    padding: var(--space-3) var(--space-6);
    border-top: 1px solid var(--border);
    background: var(--surface-muted);
  }
  @keyframes enter {
    from {
      opacity: 0;
      transform: translateY(4px) scale(0.99);
    }
  }
</style>
