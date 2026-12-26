<script lang="ts">
  import ClockIcon from '@lucide/svelte/icons/clock';
  import { href } from '../../../app/router.svelte';
  import { manager, session } from '../../../lib/session/index.svelte';
  import Button from '../../../lib/ui/Button.svelte';
  import { formatDate } from '../../../lib/ui/format';
  import { cardOf, pendingBlock } from '../cardLogic';
  import CardUpload from '../CardUpload.svelte';
  import { TID } from '../testids';
  import GatePanel from './GatePanel.svelte';
  import { resubmission } from './resubmitted.svelte';

  let checking = $state(false);
  const block = $derived(pendingBlock(cardOf(session.me)));
  async function check() {
    checking = true;
    await manager.reloadMe();
    checking = false;
  }
</script>

<GatePanel icon={ClockIcon} testid={TID.gate.pending}>
    <h1 tabindex="-1">Votre compte attend la validation d’un administrateur</h1>
    {#if resubmission.done}<p class="notice" role="status" data-testid={TID.gate.pendingResubmitted}>Demande renvoyée. Un administrateur va l’examiner.</p>{/if}
    <p class="muted">
      Compte <strong>@{session.me?.pseudonym}</strong> créé le {formatDate(session.me?.created_at)}. Un administrateur de l’association vérifie
      chaque inscription ; vous aurez accès à la carte, aux observations et aux nids dès la validation. Sur le site, la saisie n’est pas possible
      avant : l’application mobile, elle, garde vos saisies et les envoie après la validation.
    </p>
    {#if block}
      <section class="card" aria-label="Carte d’adhérent">
        <h2>Carte d’adhérent</h2>
        <p data-testid={TID.gate.pendingCard.status}>{block.text}</p>
        {#if block.button}
          <CardUpload prefix="gate.pending.card" pickLabel={block.button} onsent={() => void manager.reloadMe()} />
        {/if}
      </section>
    {/if}
    <div class="actions">
      <Button variant="primary" loading={checking} onclick={check}>Vérifier à nouveau</Button>
      <Button href={href('/compte')}>Mon profil</Button>
      <Button href={href('/compte/securite')}>Sécurité et codes de secours</Button>
      <Button href={href('/compte/donnees')}>Mes données</Button>
    </div>
    <p class="muted small">L’analyse des données sera accessible dès la validation de votre compte.</p>
</GatePanel>

<style>
  .notice {
    margin: 0;
    padding: var(--space-2) var(--space-3);
    border-radius: var(--radius-control);
    background: var(--info-surface);
    font-weight: 500;
  }
  .card {
    display: grid;
    gap: var(--space-2);
    padding: var(--space-3) var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface-muted);
    text-align: left;
  }
  .card h2 {
    font: var(--title-sm);
  }
  .card p {
    margin: 0;
  }
</style>
