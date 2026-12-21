<script lang="ts">
  import ClockIcon from '@lucide/svelte/icons/clock';
  import { href } from '../../../app/router.svelte';
  import { manager, session } from '../../../lib/session/index.svelte';
  import Button from '../../../lib/ui/Button.svelte';
  import { formatDate } from '../../../lib/ui/format';
  import { TID } from '../testids';

  let checking = $state(false);
  async function check() {
    checking = true;
    await manager.reloadMe();
    checking = false;
  }
</script>

<section class="gate" data-testid={TID.gate.pending}>
  <div class="icon"><ClockIcon size={20} strokeWidth={1.75} aria-hidden="true" /></div>
  <div class="body">
    <h1 tabindex="-1">Votre compte attend la validation d’un administrateur</h1>
    <p class="muted">
      Compte <strong>@{session.me?.pseudonym}</strong> créé le {formatDate(session.me?.created_at)}. Un administrateur de l’association vérifie
      chaque inscription ; vous aurez accès à la carte, aux observations et aux nids dès la validation. Sur le site, la saisie n’est pas possible
      avant : l’application mobile, elle, garde vos saisies et les envoie après la validation.
    </p>
    <div class="actions">
      <Button variant="primary" loading={checking} onclick={check}>Vérifier à nouveau</Button>
      <Button href={href('/compte')}>Mon profil</Button>
      <Button href={href('/compte/securite')}>Sécurité et codes de secours</Button>
      <Button href={href('/compte/donnees')}>Mes données</Button>
    </div>
    <p class="muted small">En attendant, l’<a href={href('/analyse')}>analyse des données ouvertes</a> reste accessible.</p>
  </div>
</section>

<style>
  .gate {
    display: flex;
    gap: var(--space-4);
    max-width: 720px;
    margin: var(--space-12) auto;
    padding: var(--space-6);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
  }
  .icon {
    display: grid;
    place-items: center;
    flex: none;
    width: 40px;
    height: 40px;
    border-radius: 50%;
    background: var(--warning-surface);
    color: var(--warning-text);
  }
  .body {
    display: grid;
    gap: var(--space-3);
  }
  h1 {
    font: var(--title-md);
  }
  .actions {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2);
  }
  .small {
    font: var(--text-sm);
  }
</style>
