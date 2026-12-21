<script lang="ts">
  import Button from './Button.svelte';
  import Dialog from './Dialog.svelte';
  import TextField from './TextField.svelte';

  let {
    open = $bindable(false),
    title,
    message,
    confirmLabel = 'Confirmer',
    cancelLabel = 'Annuler',
    danger = false,
    typed,
    busy = false,
    onconfirm,
    oncancel,
    testid = 'confirm',
  }: {
    open?: boolean;
    title: string;
    message: string;
    confirmLabel?: string;
    cancelLabel?: string;
    danger?: boolean;
    typed?: string;
    busy?: boolean;
    onconfirm: () => void | Promise<void>;
    oncancel?: () => void;
    testid?: string;
  } = $props();

  let entry = $state('');
  let dialog = $state<ReturnType<typeof Dialog>>();
  const ready = $derived(!typed || entry.trim() === typed);

  $effect(() => {
    if (open) entry = '';
  });

  async function confirm() {
    if (!ready) return;
    await onconfirm();
    dialog?.close();
  }
</script>

<Dialog bind:this={dialog} bind:open {title} {busy} width={440} testid="{testid}.dialog" onclose={() => oncancel?.()}>
  <p class="message">{message}</p>
  {#if typed}
    <div class="typed">
      <TextField label="Saisissez « {typed} » pour confirmer" bind:value={entry} autocomplete="off" spellcheck="false" mono />
    </div>
  {/if}
  {#snippet footer()}
    <Button variant="secondary" disabled={busy} onclick={() => dialog?.close()} testid="{testid}.cancel" data-autofocus>{cancelLabel}</Button>
    <Button variant={danger ? 'danger' : 'primary'} loading={busy} disabled={!ready} onclick={confirm} testid="{testid}.ok">{confirmLabel}</Button>
  {/snippet}
</Dialog>

<style>
  .message {
    max-width: 60ch;
  }
  .typed {
    margin-top: var(--space-4);
  }
</style>
