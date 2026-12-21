<script lang="ts">
  import { onMount } from 'svelte';
  import { config } from '../../app/config';
  import { loadReference, reference } from '../../app/reference.svelte';
  import { href } from '../../app/router.svelte';
  import { TID } from './testids';

  let { compact = false }: { compact?: boolean } = $props();
  let logoOk = $state(true);
  onMount(() => void loadReference());
  const ref = $derived(reference.value);
</script>

<footer class={['footer', { compact }]} data-testid={TID.legal.footer}>
  <div class="cols">
    <div class="text">
      <p>
        Données ouvertes sous licence <a href="https://opendatacommons.org/licenses/odbl/1-0/" rel="noreferrer">ODbL 1.0</a>, attribution « Contributeurs
        SauvBusard » · code source sous licence <a href={config.codeUrl} rel="noreferrer">MIT</a> · fond de carte
        <a href="https://openfreemap.org" rel="noreferrer">OpenFreeMap</a>, © contributeurs
        <a href="https://www.openstreetmap.org/copyright" rel="noreferrer">OpenStreetMap</a>.
      </p>
      <p data-testid={TID.legal.footerContact}>
        {#if ref}
          Responsable du traitement : {ref.data_controller} · Données personnelles :
          <a href="mailto:{ref.privacy_contact_email}">{ref.privacy_contact_email}</a>
          {#if ref.support_contact && ref.support_contact !== ref.privacy_contact_email}
            · Contact : <a href="mailto:{ref.support_contact}">{ref.support_contact}</a>
          {/if}
        {:else}
          Responsable du traitement et contact : voir <a href={href('/confidentialite')}>Confidentialité</a>.
        {/if}
      </p>
      <p class="links">
        <a href={href('/regles')}>Règles de la communauté</a>
        <a href={href('/confidentialite')}>Confidentialité</a>
        <a href={href('/a-propos')}>À propos</a>
      </p>
    </div>
    {#if logoOk}
      <img
        class="partner"
        src={config.publicUrl('partners/lpo-54-55-88.png')}
        alt="LPO Meurthe-et-Moselle, Meuse, Vosges"
        width="183"
        height="84"
        data-testid={TID.legal.footerPartnerLogo}
        onerror={() => (logoOk = false)}
      />
    {/if}
  </div>
</footer>

<style>
  .footer {
    border-top: 1px solid var(--border);
    background: var(--surface-muted);
    font: var(--text-sm);
    color: var(--text-muted);
  }
  .cols {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: var(--space-6);
    max-width: 1392px;
    margin: 0 auto;
    padding: var(--space-6) var(--space-6);
  }
  .compact .cols {
    padding: var(--space-4) var(--gutter);
    max-width: none;
  }
  .text {
    display: grid;
    gap: var(--space-2);
    max-width: 90ch;
  }
  a {
    color: var(--text);
  }
  .links {
    display: flex;
    gap: var(--space-4);
  }
  .partner {
    flex: none;
    height: auto;
    padding: var(--space-1);
    border-radius: var(--radius-control);
    background: #fff;
  }
  @media (max-width: 900px) {
    .cols {
      flex-direction: column;
      align-items: flex-start;
    }
  }
</style>
