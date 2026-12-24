<script lang="ts">
  import SmartphoneIcon from '@lucide/svelte/icons/smartphone';
  import { href } from '../../app/router.svelte';
  import { GRADE_REFUSED_SENTENCE } from '../../lib/session/grades';
  import Button from '../../lib/ui/Button.svelte';
  import AuthCard from './AuthCard.svelte';
  import { TID } from './testids';
</script>

<AuthCard title="Accès au site non autorisé" testid={TID.gradeRefused.screen}>
  <p class="sentence" data-testid={TID.gradeRefused.message}>{GRADE_REFUSED_SENTENCE}</p>
  <p class="stores">Android (Google Play, Obtainium) et iOS (App Store, SideStore).</p>
  <Button variant="primary" icon={SmartphoneIcon} href={href('/a-propos')} full testid={TID.gradeRefused.stores}>Installer l’application</Button>
  {#snippet below()}
    <a href={href('/connexion')} data-testid={TID.gradeRefused.back}>Changer de compte</a>
  {/snippet}
</AuthCard>

<style>
  .sentence {
    margin-bottom: var(--space-3);
  }
  .stores {
    margin-bottom: var(--space-4);
    color: var(--text-muted);
    font: var(--text-sm);
  }
</style>
