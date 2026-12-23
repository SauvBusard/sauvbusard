<script lang="ts">
  import { onMount } from 'svelte';
  import { config } from '../../app/config';
  import { loadReference, reference } from '../../app/reference.svelte';
  import { formatDate } from '../../lib/ui/format';
  import LegalLayout from './LegalLayout.svelte';
  import { TID } from './testids';

  onMount(() => void loadReference());
  const ref = $derived(reference.value);
</script>

<LegalLayout
  title="Confidentialité"
  lead="Ce que SauvBusard enregistre, pourquoi, combien de temps, et comment exercer vos droits."
  canonical="{config.pagesUrl}/privacy/"
  testid={TID.legal.privacyScreen}
>
  {#snippet meta()}
    {#if ref?.privacy_policy_version}<span>Politique du {formatDate(ref.privacy_policy_version)}</span>{/if}
  {/snippet}
  {#snippet aside()}
    <h2>Responsable et contact</h2>
    {#if ref}
      <dl>
        <dt>Responsable du traitement</dt>
        <dd>{ref.data_controller}</dd>
        <dt>Données personnelles</dt>
        <dd><a href="mailto:{ref.privacy_contact_email}">{ref.privacy_contact_email}</a></dd>
      </dl>
    {:else}
      <p class="muted">Coordonnées indisponibles : consultez le texte de référence.</p>
    {/if}
  {/snippet}
  <h2>En bref</h2>
  <ul>
    <li>Aucun email n’est demandé : votre identifiant est un pseudonyme.</li>
    <li>Aucun traceur, aucune mesure d’audience, aucun cookie publicitaire. Le seul cookie est celui de la session (technique, nécessaire).</li>
    <li>
      Les positions des nids et des observations sont exactes et réservées aux membres vérifiés : chaque compte est validé par un administrateur avec la
      carte d’adhérent LPO. Seul le contact de l’agriculteur reste limité à l’auteur du nid, aux coordinateurs du secteur et aux administrateurs.
    </li>
    <li>
      Pour vérifier votre adhésion, une photo de votre carte d’adhérent LPO est demandée à l’inscription ; seuls vous et les administrateurs la voient, elle
      est conservée tant que votre compte existe et effacée avec lui.
    </li>
    <li>Les contacts des agriculteurs ne sont jamais publiés ni exportés depuis les tableaux.</li>
    <li>
      Vous pouvez exporter toutes vos données et supprimer votre compte depuis Compte &gt; Mes données{#if ref?.account_deletion_grace_days}
        (délai d’annulation de {ref.account_deletion_grace_days}&nbsp;jours){/if}.
    </li>
  </ul>
  <h2>Historique des modifications</h2>
  <p>
    Pour protéger les données de recensement contre l’écrasement, l’erreur ou la malveillance (intégrité et correction des données), chaque création,
    modification, mise en corbeille, restauration ou retour arrière d’une observation, d’un nid, d’une visite, d’un poussin, d’une photo ou d’une vidéo
    ajoute une version : on met à jour, on n’écrase pas, et un administrateur peut revenir en arrière.
  </p>
  <ul>
    <li>Enregistré : qui a changé quoi et quand, c’est-à-dire l’id et le pseudonyme du compte, son rôle, le canal (app, site, jeton, administration), la date et le contenu de chaque version. Le contact d’un agriculteur n’y figure jamais.</li>
    <li>Lisible par l’auteur, le coordinateur du secteur et les administrateurs ; le retour à une version est réservé aux administrateurs.</li>
    <li>Conservé aussi longtemps que le contenu, et supprimé avec lui à la fin des 90&nbsp;jours de corbeille ; rendu anonyme quand le compte est effacé.</li>
  </ul>
  <h2>Hébergement et tiers</h2>
  <p>
    L’application est servie par un serveur de l’association. Les seuls services tiers contactés par votre navigateur sont les tuiles de carte
    OpenFreeMap et les orthophotos de l’IGN, sans cookie ni transmission de l’adresse de la page. La commune et le lieu-dit d’un nid sont déduits de
    sa position dans votre navigateur, sans rien envoyer ; hors de la zone couverte, le bouton « Rechercher en ligne » envoie, seulement quand vous
    cliquez, la position arrondie à environ 100 m à geo.api.gouv.fr et à l’IGN.
  </p>
</LegalLayout>

<style>
  ul {
    display: grid;
    gap: var(--space-2);
    padding-left: var(--space-6);
  }
  dl {
    display: grid;
    gap: var(--space-1);
    margin: 0;
  }
  dt {
    color: var(--text-muted);
    font: var(--text-xs);
    margin-top: var(--space-2);
  }
  dd {
    margin: 0;
    overflow-wrap: anywhere;
  }
</style>
