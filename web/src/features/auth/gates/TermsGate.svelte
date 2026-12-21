<script lang="ts">
  import { onMount } from 'svelte';
  import { loadReference, reference } from '../../../app/reference.svelte';
  import { api } from '../../../lib/api';
  import { manager, problemMessage } from '../../../lib/session/index.svelte';
  import Button from '../../../lib/ui/Button.svelte';
  import { formatDate } from '../../../lib/ui/format';
  import { RULES } from '../../public/rules';
  import AuthCard from '../AuthCard.svelte';
  import ErrorLine from '../ErrorLine.svelte';
  import { TID } from '../testids';

  let busy = $state(false);
  let error = $state<string | null>(null);
  onMount(() => void loadReference());
  const version = $derived(reference.value?.terms_version ?? '');

  async function accept() {
    busy = true;
    error = null;
    try {
      await api('/me/terms', { method: 'POST', body: { accepted_terms_version: version } });
      await manager.reloadMe();
    } catch (e) {
      error = problemMessage(e);
    } finally {
      busy = false;
    }
  }
</script>

<AuthCard title="Règles de la communauté" lead={version ? `Nouvelle version du ${formatDate(version)}, à accepter pour continuer.` : undefined} width={620} testid={TID.gate.terms}>
  <div class="content">
    <ol>
      {#each RULES as rule, i (i)}<li>{rule}</li>{/each}
    </ol>
    <ErrorLine message={error} />
    <div class="actions">
      <Button variant="quiet" onclick={() => manager.logout()} testid={TID.gate.logout}>Se déconnecter</Button>
      <Button variant="primary" loading={busy} disabled={!version} onclick={accept} testid={TID.gate.termsAccept}>J’accepte</Button>
    </div>
  </div>
</AuthCard>

<style>
  .content {
    display: grid;
    gap: var(--space-3);
  }
  ol {
    display: grid;
    gap: var(--space-2);
    padding-left: var(--space-6);
    font: var(--text-md);
  }
  .actions {
    display: flex;
    justify-content: flex-end;
    gap: var(--space-2);
    margin-top: var(--space-2);
  }
</style>
