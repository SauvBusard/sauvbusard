<script lang="ts">
  import { onDestroy } from 'svelte';
  import { DEFAULT_CARD_POLICY, reference } from '../../app/reference.svelte';
  import type { MembershipCard } from '../../lib/session/types';
  import Button from '../../lib/ui/Button.svelte';
  import ConfirmDialog from '../../lib/ui/ConfirmDialog.svelte';
  import CardPicker from './CardPicker.svelte';
  import { CARD_TEXT, cardOptions, sendingText } from './cardLogic';
  import { CardPrep } from './cardPrep.svelte';
  import { CardSender } from './cardSender.svelte';

  let {
    prefix,
    pickLabel,
    pickTestid = `${prefix}.pick`,
    confirmReplace = false,
    onsent,
    onbusy,
  }: {
    prefix: string;
    pickLabel: string;
    pickTestid?: string;
    confirmReplace?: boolean;
    onsent: (card: MembershipCard) => void;
    onbusy?: (busy: boolean) => void;
  } = $props();

  const prep = new CardPrep(cardOptions(reference.value?.membership_card ?? DEFAULT_CARD_POLICY));
  const sender = new CardSender();
  let confirmOpen = $state(false);
  let picker = $state<ReturnType<typeof CardPicker>>();

  $effect(() => onbusy?.(sender.busy));
  onDestroy(() => prep.dispose());

  export function open() {
    picker?.open();
  }

  async function send() {
    const bytes = prep.prepared?.bytes;
    if (!bytes) return;
    const card = await sender.send(bytes);
    if (!card) return;
    prep.clear();
    sender.reset();
    onsent(card);
  }

  async function retry() {
    const card = await sender.retry();
    if (!card) return;
    prep.clear();
    sender.reset();
    onsent(card);
  }

  function ask() {
    if (confirmReplace) confirmOpen = true;
    else void send();
  }

  const phase = $derived(sender.state);
</script>

<div class="upload">
  <CardPicker bind:this={picker} {prep} testid={prefix} {pickTestid} {pickLabel} disabled={sender.busy} root={false}>
    {#snippet actions()}
      <Button size="sm" variant="primary" disabled={sender.busy} loading={sender.busy} onclick={ask} testid="{prefix}.send">{CARD_TEXT.send}</Button>
    {/snippet}
  </CardPicker>

  {#if phase.phase === 'uploading'}
    <div class="progress" data-testid="{prefix}.progress" aria-live="polite">
      <p>{sendingText(phase.percent)}</p>
      <progress max="100" value={phase.percent} aria-label="Envoi de votre carte d’adhérent"></progress>
      <p class="hint">{CARD_TEXT.leave}</p>
    </div>
  {:else if phase.phase === 'failed'}
    <div class="failed" role="alert">
      <p data-testid="{prefix}.error">{phase.message}</p>
      <Button size="sm" onclick={retry} testid="{prefix}.retry">{CARD_TEXT.retry}</Button>
    </div>
  {/if}
</div>

<ConfirmDialog
  bind:open={confirmOpen}
  title="Envoyer une nouvelle carte"
  message={CARD_TEXT.replaceConfirm}
  confirmLabel={CARD_TEXT.send}
  onconfirm={send}
/>

<style>
  .upload {
    display: grid;
    gap: var(--space-2);
    min-width: 0;
  }
  .progress,
  .failed {
    display: grid;
    gap: var(--space-2);
    padding: var(--space-2) var(--space-3);
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    font: var(--text-sm);
  }
  .failed {
    border-color: var(--danger);
    background: var(--danger-surface);
    color: var(--danger);
  }
  .failed > :global(button) {
    justify-self: start;
  }
  p {
    margin: 0;
  }
  .hint {
    color: var(--text-muted);
  }
  progress {
    width: 100%;
    height: 8px;
    accent-color: var(--primary);
  }
</style>
