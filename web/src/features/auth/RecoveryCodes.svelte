<script lang="ts">
  import CopyIcon from '@lucide/svelte/icons/copy';
  import DownloadIcon from '@lucide/svelte/icons/download';
  import Button from '../../lib/ui/Button.svelte';
  import Checkbox from '../../lib/ui/Checkbox.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { CARD_TEXT, sendingText } from './cardLogic';
  import type { CardSender } from './cardSender.svelte';
  import { TID } from './testids';

  let {
    codes,
    pseudonym,
    oncontinue,
    card,
  }: { codes: string[]; pseudonym: string; oncontinue: () => void; card?: { sender: CardSender; onretry: () => void } } = $props();
  let noted = $state(false);
  const text = $derived(`Codes de secours SauvBusard pour ${pseudonym}\nChaque code ne sert qu’une fois.\n\n${codes.join('\n')}\n`);

  async function copy() {
    try {
      await navigator.clipboard.writeText(codes.join('\n'));
      toast('Codes copiés.', { tone: 'success' });
    } catch {
      toast('Impossible de copier : sélectionnez les codes à la main.', { tone: 'error' });
    }
  }

  function download() {
    const url = URL.createObjectURL(new Blob([text], { type: 'text/plain;charset=utf-8' }));
    const a = document.createElement('a');
    a.href = url;
    a.download = `sauvbusard-codes-de-secours-${pseudonym}.txt`;
    a.click();
    setTimeout(() => URL.revokeObjectURL(url), 5000);
  }
</script>

<div class="content" data-testid={TID.recoveryCodes.screen}>
  <p class="warn">
    Ces 10 codes ne seront plus jamais affichés. Ils remplacent l’email pour récupérer votre compte : gardez-les hors de cet ordinateur (papier,
    gestionnaire de mots de passe).
  </p>
  <ol class="codes" data-testid={TID.recoveryCodes.list}>
    {#each codes as code, i (code)}
      <li><span class="n tnum">{i + 1}</span><code>{code}</code></li>
    {/each}
  </ol>
  <div class="actions">
    <Button size="sm" icon={CopyIcon} onclick={copy} testid={TID.recoveryCodes.copy}>Copier</Button>
    <Button size="sm" icon={DownloadIcon} onclick={download} testid={TID.recoveryCodes.download}>Télécharger .txt</Button>
  </div>
  {#if card}
    <div class={['card-status', card.sender.state.phase]} data-testid={TID.recoveryCodes.cardStatus} data-phase={card.sender.state.phase} aria-live="polite">
      {#if card.sender.state.phase === 'uploading'}
        <p>{sendingText(card.sender.state.percent)}</p>
        <progress max="100" value={card.sender.state.percent} aria-label="Envoi de votre carte d’adhérent"></progress>
        <p class="muted small">{CARD_TEXT.leave}</p>
      {:else if card.sender.state.phase === 'done'}
        <p>{CARD_TEXT.sent}</p>
      {:else if card.sender.state.phase === 'failed'}
        <p>{CARD_TEXT.failedAfterRegistration}</p>
        <p class="muted small">{card.sender.message}</p>
        <Button size="sm" onclick={card.onretry} testid={TID.recoveryCodes.cardRetry}>{CARD_TEXT.retry}</Button>
      {/if}
    </div>
  {/if}
  <Checkbox bind:checked={noted} label="J’ai noté mes codes de secours en lieu sûr" testid={TID.recoveryCodes.confirm} />
  <Button variant="primary" full disabled={!noted} onclick={oncontinue} testid={TID.recoveryCodes.continue}>Continuer</Button>
</div>

<style>
  .content {
    display: grid;
    gap: var(--space-4);
  }
  .warn {
    padding: var(--space-2) var(--space-3);
    border-radius: var(--radius-control);
    background: var(--warning-surface);
    color: var(--warning-text);
    font: var(--text-sm);
  }
  .codes {
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: var(--space-1) var(--space-4);
    margin: 0;
    padding: var(--space-3) var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    background: var(--surface-muted);
    list-style: none;
  }
  li {
    display: flex;
    align-items: baseline;
    gap: var(--space-2);
  }
  .n {
    width: 1.5em;
    color: var(--text-muted);
    font: var(--text-xs);
    text-align: right;
  }
  code {
    font-size: 0.875rem;
    letter-spacing: 0.04em;
  }
  .actions {
    display: flex;
    gap: var(--space-2);
  }
  .card-status {
    display: grid;
    gap: var(--space-2);
    padding: var(--space-2) var(--space-3);
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    font: var(--text-sm);
  }
  .card-status p {
    margin: 0;
  }
  .card-status.failed {
    border-color: var(--danger);
    background: var(--danger-surface);
  }
  .card-status.failed > :global(button) {
    justify-self: start;
  }
  .card-status.done {
    border-color: var(--primary);
  }
  progress {
    width: 100%;
    height: 8px;
    accent-color: var(--primary);
  }
  .small {
    font: var(--text-xs);
  }
</style>
