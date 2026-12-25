<script lang="ts">
  import type { Snippet } from 'svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import { TID } from './testids';

  let {
    open = $bindable(false),
    title,
    consequence,
    confirmLabel = 'Confirmer',
    confirmTestid = TID.confirm,
    danger = false,
    typed,
    busy = false,
    disabled = false,
    error = null,
    onconfirm,
    children,
  }: {
    open?: boolean;
    title: string;
    consequence: string;
    confirmLabel?: string;
    confirmTestid?: string;
    danger?: boolean;
    typed?: string;
    busy?: boolean;
    disabled?: boolean;
    error?: string | null;
    onconfirm: () => void | Promise<void>;
    children?: Snippet;
  } = $props();

  let entry = $state('');
  let dialog = $state<ReturnType<typeof Dialog>>();
  const ready = $derived((!typed || entry.trim() === typed) && !disabled);

  $effect(() => {
    if (open) entry = '';
  });

  async function confirm() {
    if (!ready || busy) return;
    await onconfirm();
  }

  export function close() {
    dialog?.close();
  }
</script>

{#if open}
<Dialog bind:this={dialog} bind:open {title} {busy} width={460} testid="{TID.confirm}.dialog">
  <p class="consequence">{consequence}</p>
  {#if children}<div class="extra">{@render children()}</div>{/if}
  {#if typed}
    <div class="extra">
      <TextField label="Saisissez « {typed} » pour confirmer" bind:value={entry} autocomplete="off" spellcheck="false" mono testid="{TID.confirm}.typed" />
    </div>
  {/if}
  {#if error}<p class="error" role="alert">{error}</p>{/if}
  {#snippet footer()}
    <Button variant="secondary" disabled={busy} onclick={() => dialog?.close()} testid="{TID.confirm}.cancel" data-autofocus={typed || children ? undefined : true}>Annuler</Button>
    <Button variant={danger ? 'danger' : 'primary'} loading={busy} disabled={!ready} onclick={confirm} testid={confirmTestid}>{confirmLabel}</Button>
  {/snippet}
</Dialog>
{/if}

<style>
  .consequence {
    max-width: 60ch;
  }
  .extra {
    margin-top: var(--space-4);
    display: grid;
    gap: var(--space-3);
  }
  .error {
    margin-top: var(--space-3);
    color: var(--danger);
  }
</style>
