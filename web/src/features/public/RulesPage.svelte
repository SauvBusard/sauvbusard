<script lang="ts">
  import { onMount } from 'svelte';
  import { config } from '../../app/config';
  import { loadReference, reference } from '../../app/reference.svelte';
  import { formatDate } from '../../lib/ui/format';
  import LegalLayout from './LegalLayout.svelte';
  import { RULES } from './rules';
  import { TID } from './testids';

  onMount(() => void loadReference());
  const version = $derived(reference.value?.terms_version);
</script>

<LegalLayout
  title="Règles de la communauté"
  lead="Acceptées à l’inscription. Elles s’appliquent aux observations, fiches, photos, vidéos et notes publiées dans SauvBusard."
  canonical="{config.pagesUrl}/rules/"
  testid={TID.legal.rulesScreen}
>
  {#snippet meta()}
    <span data-testid={TID.legal.rulesVersion}>{version ? `Version du ${formatDate(version)}` : 'Version en cours'}</span>
  {/snippet}
  <ol class="rules" data-testid={TID.legal.rulesList}>
    {#each RULES as rule, i (i)}
      <li><span class="n tnum">{i + 1}</span><p>{rule}</p></li>
    {/each}
  </ol>
  <h2>Signaler un contenu</h2>
  <p>
    Chaque fiche, photo, vidéo et profil a un menu « Signaler ». Un signalement est examiné sous 24&nbsp;h. Vous pouvez aussi masquer un utilisateur :
    ses contenus ne vous sont plus montrés.
  </p>
  {#if reference.value?.support_contact}
    <p>Contact de modération : <a href="mailto:{reference.value.support_contact}">{reference.value.support_contact}</a>.</p>
  {/if}
</LegalLayout>

<style>
  .rules {
    display: grid;
    gap: 0;
    margin: 0;
    padding: 0;
    list-style: none;
    border-top: 1px solid var(--border);
  }
  li {
    display: grid;
    grid-template-columns: 32px 1fr;
    gap: var(--space-3);
    padding: var(--space-4) 0;
    border-bottom: 1px solid var(--border);
  }
  .n {
    display: grid;
    place-items: center;
    width: 28px;
    height: 28px;
    border-radius: 50%;
    background: var(--surface-selected);
    color: var(--primary);
    font: 600 0.875rem/1 var(--font-sans);
  }
</style>
