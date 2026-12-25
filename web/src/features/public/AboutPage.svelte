<script lang="ts">
  import { onMount } from 'svelte';
  import { config } from '../../app/config';
  import { loadReference, reference } from '../../app/reference.svelte';
  import LegalLayout from './LegalLayout.svelte';
  import { TID } from './testids';

  onMount(() => void loadReference());
  const ref = $derived(reference.value);
  const version = import.meta.env.VITE_APP_VERSION ?? 'dev';
</script>

<LegalLayout title="À propos" lead="SauvBusard, outil de suivi et de protection des busards nicheurs dans les cultures." testid={TID.legal.aboutScreen}>
  {#snippet meta()}<span>Version {version}</span>{/snippet}
  {#snippet aside()}
    <img class="partner" src={config.publicUrl('partners/lpo-54-55-88.png')} alt="LPO Meurthe-et-Moselle, Meuse, Vosges" width="248" height="114" />
    {#if ref?.support_contact}
      <p>Contact : <a href="mailto:{ref.support_contact}">{ref.support_contact}</a></p>
    {/if}
  {/snippet}
  <p>
    Projet mené avec LPO Meurthe-et-Moselle, Meuse, Vosges (association locale LPO). Les bénévoles notent leurs observations, localisent les nids et
    organisent leur protection avec les agriculteurs avant la moisson ; les responsables de secteur suivent leur secteur ; les données restent
    réservées aux membres vérifiés : chaque compte est validé avec la carte d’adhérent LPO.
  </p>
  <h2>Application mobile</h2>
  <p>
    Pour le terrain, utilisez l’application Android ou iOS : saisie hors ligne, photos, fiche de nid.
    Sur iPhone et iPad, elle est sur l’<a href="https://apps.apple.com/fr/app/sauvbusard/id6850321501" target="_blank" rel="noreferrer" data-testid={TID.legal.aboutAppStore}>App Store</a>.
    <a href="{config.pagesUrl}/" target="_blank" rel="noreferrer">Instructions d’installation</a> pour Android et les autres canaux.
  </p>
  <h2>Licences</h2>
  <ul>
    <li>Code source sous licence MIT : <a href={config.codeUrl} rel="noreferrer">{config.codeUrl.replace('https://', '')}</a>.</li>
    <li>Données du suivi : réservées aux membres inscrits et validés, pour le travail de conservation ; ne pas les diffuser.</li>
    <li>Police IBM Plex Sans (SIL Open Font License 1.1), icônes Lucide (ISC), carte MapLibre (BSD-3-Clause).</li>
  </ul>
</LegalLayout>

<style>
  .partner {
    width: 100%;
    height: auto;
    padding: var(--space-2);
    border-radius: var(--radius-control);
    background: #fff;
  }
  ul {
    display: grid;
    gap: var(--space-2);
    padding-left: var(--space-6);
  }
</style>
