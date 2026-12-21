<script lang="ts">
  import ShieldAlertIcon from '@lucide/svelte/icons/shield-alert';
  import { href, navigate, router } from '../../../app/router.svelte';
  import { manager, session } from '../../../lib/session/index.svelte';
  import Button from '../../../lib/ui/Button.svelte';
  import { TID } from '../testids';

  async function relogin() {
    const next = `${router.path}${router.search}`;
    await manager.logout();
    navigate(`/connexion?suite=${encodeURIComponent(next)}`, { replace: true });
  }
</script>

<section class="gate" data-testid={TID.gate.mfaRequired}>
  <div class="icon"><ShieldAlertIcon size={20} strokeWidth={1.75} aria-hidden="true" /></div>
  <div class="body">
    <h1 tabindex="-1">Double authentification requise</h1>
    {#if session.me?.totp_enabled}
      <p class="muted">L’administration exige une session ouverte avec votre code d’authentification. Reconnectez-vous en saisissant ce code.</p>
      <div class="actions"><Button variant="primary" onclick={relogin}>Se reconnecter avec la 2FA</Button></div>
    {:else}
      <p class="muted">
        L’administration exige la double authentification. Activez-la dans votre compte : la session en cours sera alors reconnue comme sûre.
      </p>
      <div class="actions"><Button variant="primary" href={href('/compte/securite')} testid={TID.gate.mfaRequiredEnable}>Activer maintenant</Button></div>
    {/if}
  </div>
</section>

<style>
  .gate {
    display: flex;
    gap: var(--space-4);
    max-width: 680px;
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
    background: var(--info-surface);
    color: var(--info);
  }
  .body {
    display: grid;
    gap: var(--space-3);
  }
  h1 {
    font: var(--title-md);
  }
</style>
