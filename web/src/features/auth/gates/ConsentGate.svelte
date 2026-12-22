<script lang="ts">
  import { onMount } from 'svelte';
  import { loadReference, reference } from '../../../app/reference.svelte';
  import { href } from '../../../app/router.svelte';
  import { api } from '../../../lib/api';
  import { manager, problemMessage } from '../../../lib/session/index.svelte';
  import Button from '../../../lib/ui/Button.svelte';
  import { formatDate } from '../../../lib/ui/format';
  import AuthCard from '../AuthCard.svelte';
  import ErrorLine from '../ErrorLine.svelte';
  import { TID } from '../testids';

  let busy = $state(false);
  let error = $state<string | null>(null);
  onMount(() => void loadReference());
  const version = $derived(reference.value?.privacy_policy_version ?? '');

  async function accept() {
    busy = true;
    error = null;
    try {
      await api('/me/consents', { method: 'POST', body: { privacy_policy_version: version } });
      await manager.reloadMe();
    } catch (e) {
      error = problemMessage(e);
    } finally {
      busy = false;
    }
  }
</script>

<AuthCard title="Nouvelle politique de confidentialité" width={560} testid={TID.gate.consent}>
  <div class="content">
    <p>
      La politique de confidentialité a changé{#if version} (version du {formatDate(version)}){/if}. Prenez-en connaissance pour continuer à utiliser
      SauvBusard.
    </p>
    <p><a href={href('/confidentialite')} target="_blank">Lire la politique de confidentialité</a></p>
    <ErrorLine message={error} />
    <div class="actions">
      <Button variant="quiet" onclick={() => manager.logout()} testid={TID.gate.logout}>Se déconnecter</Button>
      <Button variant="primary" loading={busy} disabled={!version} onclick={accept} testid={TID.gate.consentAccept}>J’accepte</Button>
    </div>
  </div>
</AuthCard>

<style>
  .content {
    display: grid;
    gap: var(--space-3);
  }
  .actions {
    display: flex;
    justify-content: flex-end;
    gap: var(--space-2);
    margin-top: var(--space-2);
  }
</style>
