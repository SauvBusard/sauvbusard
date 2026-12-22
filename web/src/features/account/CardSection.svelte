<script lang="ts">
  import { onMount } from 'svelte';
  import { manager, session } from '../../lib/session/index.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { accountBlock, cardOf, CARD_TEXT } from '../auth/cardLogic';
  import CardUpload from '../auth/CardUpload.svelte';
  import CardViewerShell from '../auth/CardViewerShell.svelte';
  import { cardErrorMessage } from '../auth/membershipCard';
  import { formatDate } from '../../lib/ui/format';
  import Section from './Section.svelte';
  import { TID } from './testids';

  const me = $derived(session.me);
  const card = $derived(cardOf(me));
  const block = $derived(accountBlock(card));
  const active = $derived(me?.status === 'active');
  let viewing = $state(false);
  let section = $state<HTMLElement>();

  onMount(() => {
    if (window.location.hash === '#carte') section?.scrollIntoView({ block: 'start' });
  });

  function sent() {
    toast(CARD_TEXT.sent, { tone: 'success' });
    void manager.reloadMe();
  }

  const failure = (e: unknown) => {
    const err = e as { status?: number; code?: string };
    return err.status === 404 ? 'Aucune carte n’a été envoyée.' : cardErrorMessage(err.status ?? 0, err.code ?? 'internal');
  };
</script>

{#if card.state !== 'not_required'}
  <div id="carte" bind:this={section}>
    <Section title="Carte d’adhérent LPO" description="Visible de vous et des administrateurs de l’association, conservée tant que votre compte existe." testid={TID.card.section}>
      <p class="status" data-testid={TID.card.status}>{block.text}</p>
      <div class="row">
        {#if block.canView}
          <Button onclick={() => (viewing = true)} testid={TID.card.view}>Voir ma carte</Button>
        {/if}
      </div>
      {#if block.replace}
        <CardUpload prefix="account.card" pickTestid={TID.card.replace} pickLabel={block.replace} confirmReplace={active && block.canView} onsent={sent} />
      {/if}
    </Section>
  </div>

  <CardViewerShell
    bind:open={viewing}
    title="Ma carte d’adhérent"
    subtitle={card.submitted_at ? `Envoyée le ${formatDate(card.submitted_at)}. Visible de vous et des seuls administrateurs.` : 'Visible de vous et des seuls administrateurs.'}
    alt="Votre carte d’adhérent LPO"
    path="/me/membership-card"
    prefix="account.card.viewer"
    dialogTestid={TID.card.viewer}
    errorTestid="account.card.viewer.error"
    errorText={failure}
  />
{/if}

<style>
  .status {
    margin: 0;
  }
  .row {
    display: flex;
    gap: var(--space-2);
  }
  .row:empty {
    display: none;
  }
</style>
