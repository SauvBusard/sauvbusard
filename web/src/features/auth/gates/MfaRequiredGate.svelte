<script lang="ts">
  import ShieldAlertIcon from '@lucide/svelte/icons/shield-alert';
  import { href, navigate, router } from '../../../app/router.svelte';
  import { manager, session } from '../../../lib/session/index.svelte';
  import Button from '../../../lib/ui/Button.svelte';
  import { TID } from '../testids';
  import GatePanel from './GatePanel.svelte';

  async function relogin() {
    const next = `${router.path}${router.search}`;
    await manager.logout();
    navigate(`/connexion?suite=${encodeURIComponent(next)}`, { replace: true });
  }
</script>

<GatePanel icon={ShieldAlertIcon} tone="info" testid={TID.gate.mfaRequired}>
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
</GatePanel>
