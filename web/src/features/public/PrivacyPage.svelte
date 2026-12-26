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
    <li>
      Votre identifiant est un pseudonyme, seul visible des autres membres. Pour vous reconnaître comme adhérent, l’inscription demande aussi votre prénom, votre nom
      et une adresse e-mail : seuls vous et les administrateurs les voient, ils ne sont jamais publiés ni exportés, vous pouvez les corriger dans Compte &gt; Profil et ils
      sont effacés avec votre compte. Aucun e-mail ne vous est envoyé.
    </li>
    <li>Aucun traceur, aucune mesure d’audience, aucun cookie publicitaire. Le seul cookie est celui de la session (technique, nécessaire).</li>
    <li>
      Les positions des nids et des observations sont exactes et réservées aux membres vérifiés : chaque compte est validé par un administrateur avec la
      carte d’adhérent LPO. Seul le contact de l’agriculteur reste limité à l’auteur du nid, aux responsables du secteur, aux manageurs de données et aux administrateurs en session avec double authentification.
    </li>
    <li>
      Pour vérifier votre adhésion, une photo de votre carte d’adhérent LPO est demandée à l’inscription ; seuls vous et les administrateurs la voient, elle
      est conservée tant que votre compte existe et effacée avec lui.
    </li>
    <li>
      Les journées de terrain (date, kilomètres, temps passé, moyen de déplacement, secteur, motif) sont saisies à la main : aucune trace GPS, aucune position
      enregistrée. L’estimation des kilomètres est calculée dans votre navigateur ou dans l’app et n’est jamais enregistrée.
    </li>
    <li>
      Les contacts des agriculteurs ne sont jamais publiés ; ils ne figurent dans le classeur national (Excel) que pour les personnes qui les voient déjà (auteur du nid,
      coordinateur du secteur, administrateur).
    </li>
    <li>Le N° d’intervenant national, facultatif, n’est utilisé que pour remplir le classeur national.</li>
    <li>
      Vous pouvez exporter toutes vos données et supprimer votre compte depuis Compte &gt; Mes données{#if ref?.account_deletion_grace_days}
        (délai d’annulation de {ref.account_deletion_grace_days}&nbsp;jours){/if}.
    </li>
  </ul>
  <h2>Historique des modifications</h2>
  <p>
    Pour protéger les données de recensement contre l’écrasement, l’erreur ou la malveillance (intégrité et correction des données), chaque création,
    modification, mise en corbeille, restauration ou retour arrière d’une observation, d’un nid, d’une visite, d’un poussin, d’une journée de terrain, d’une photo ou d’une vidéo
    ajoute une version : on met à jour, on n’écrase pas, et un administrateur peut revenir en arrière.
  </p>
  <ul>
    <li>Enregistré : qui a changé quoi et quand, c’est-à-dire l’id et le pseudonyme du compte, son rôle, le canal (app, site, jeton, administration), la date et le contenu de chaque version. Le contact d’un agriculteur n’y figure jamais.</li>
    <li>Lisible par l’auteur, le coordinateur du secteur et les administrateurs ; le retour à une version est réservé aux administrateurs.</li>
    <li>Conservé aussi longtemps que le contenu, et supprimé avec lui à la fin des 90&nbsp;jours de corbeille ; rendu anonyme quand le compte est effacé.</li>
  </ul>
  <h2>Effort de terrain et valorisation du bénévolat</h2>
  <p>
    Pour établir le bilan de l’effort de protection (« Mission rapaces ») et valoriser le bénévolat, chaque membre peut déclarer ses journées de terrain :
    date, kilomètres, temps passé, moyen de déplacement, secteur et motif, avec le statut salarié ou bénévole du compte (fixé par un administrateur) et,
    facultativement, une commune de départ. La commune de départ est enregistrée au niveau de la commune (code INSEE, nom, centre de la commune), jamais
    une adresse, et ne sert qu’à estimer les kilomètres. Vos journées sont visibles de vous, des coordinateurs du secteur concerné et des administrateurs.
    Elles suivent la durée de vie des autres contenus : corbeille de 90&nbsp;jours, puis effacement ; à la suppression du compte, elles sont effacées ou
    anonymisées (sans auteur ni motif) selon votre choix. Elles ne figurent jamais dans les données d’analyse ni dans les exports publics.
  </p>
  <h2>Hébergement et tiers</h2>
  <p>
    L’application est servie par un serveur de l’association. Les seuls services tiers contactés par votre navigateur sont les tuiles de carte
    OpenFreeMap et les orthophotos de l’IGN, sans cookie ni transmission de l’adresse de la page. La commune et le lieu-dit d’un nid sont déduits de
    sa position dans votre navigateur, sans rien envoyer ; hors de la zone couverte, le bouton « Rechercher en ligne » envoie, seulement quand vous
    cliquez, la position arrondie à environ 100 m à geo.api.gouv.fr et à l’IGN.
  </p>
  <p>
    Si vous branchez un assistant d’IA (serveur MCP) avec un jeton d’accès personnel, les données que vous consultez avec lui, positions exactes comprises,
    et celles que vous lui faites écrire partent chez le fournisseur d’IA que vous avez choisi (Anthropic, OpenAI, Mistral…), sous votre responsabilité et avec
    votre propre compte. Chaque modification faite avec un jeton est inscrite dans votre journal de sécurité.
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
