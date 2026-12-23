<script lang="ts">
  import { breedingGroups } from '../../../lib/glossary';
  import Button from '../../../lib/ui/Button.svelte';
  import Dialog from '../../../lib/ui/Dialog.svelte';
  import { TAG_STATUS_HELP } from '../../../lib/table/tagstatus';
  import { TID } from '../testids';

  let { open = $bindable(false) }: { open?: boolean } = $props();

  const columns: [string, string, string][] = [
    ['Date', 'jj/mm/aaaa ou aaaa-mm-jj', 'obligatoire'],
    ['Heure', 'hh:mm ou 9h32', 'obligatoire'],
    ['Latitude, Longitude', 'degrés décimaux, virgule ou point', 'obligatoire (ou « Placer sur la carte »)'],
    ['Espèce', 'nom français ou code (pygargus, cyaneus…)', 'défaut : indéterminé'],
    ['Sexe/âge', 'Mâle, Femelle, Couple, Immature, Type femelle, Indéterminé', 'défaut : indéterminé'],
    ['Indice', `chiffre de 0 à 9 : ${breedingGroups().flatMap((g) => g.items).map((i) => `${i.code} ${i.label.toLowerCase()}`).join(', ')}`, 'défaut : 1'],
    ['Marquage', TAG_STATUS_HELP, 'défaut : indéterminé'],
    ['Marque', 'code de marque alaire, gardé si le marquage est « Marque lue »', 'facultatif'],
    ['Effectif', 'entier de 1 à 999', 'défaut : 1'],
    ['Notes', 'texte libre, 2 000 caractères', 'facultatif'],
  ];
</script>

<Dialog bind:open title="Aide à la saisie en série" width={680} testid={TID.series.helpDialog}>
  <p class="lead">Copiez des cellules depuis votre tableur et collez-les dans la page : au plus 200 lignes par envoi, chaque ligne est vérifiée avant l’enregistrement.</p>
  <table>
    <thead><tr><th scope="col">Colonne</th><th scope="col">Valeurs acceptées</th><th scope="col">Règle</th></tr></thead>
    <tbody>
      {#each columns as [name, values, rule] (name)}
        <tr><th scope="row">{name}</th><td>{values}</td><td>{rule}</td></tr>
      {/each}
    </tbody>
  </table>
  <p class="lead">Les abréviations (BSM, BC, BDR…) sont reconnues comme des propositions : une correction groupée vous est proposée. Les positions des observations sensibles sont floutées pour les autres bénévoles, comme dans le formulaire.</p>
  {#snippet footer()}
    <Button variant="primary" onclick={() => (open = false)}>Fermer</Button>
  {/snippet}
</Dialog>

<style>
  .lead {
    margin: 0 0 var(--space-3);
    font: var(--text-md);
    color: var(--text-muted);
  }
  table {
    width: 100%;
    margin-bottom: var(--space-3);
    border-collapse: collapse;
    font: var(--text-sm);
  }
  th,
  td {
    padding: var(--space-1) var(--space-2);
    border-bottom: 1px solid var(--border);
    text-align: left;
    vertical-align: top;
  }
  thead th {
    color: var(--text-muted);
  }
  tbody th {
    font-weight: 600;
    white-space: nowrap;
  }
</style>
