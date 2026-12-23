<script lang="ts">
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import { communeLabel, type Commune, type Place } from './places';

  let {
    insee,
    commune,
    auto,
    differs,
    outOfArea,
    searching,
    error,
    onfill,
    ononline,
    testid,
  }: {
    insee: string;
    commune: Commune | null;
    auto: boolean;
    differs: Place | null;
    outOfArea: boolean;
    searching: boolean;
    error: string | null;
    onfill: () => void;
    ononline: () => void;
    testid: string;
  } = $props();
</script>

<div class="place">
  {#if insee.trim()}
    <div class="commune" data-testid={testid}>
      <strong>{commune ? communeLabel(commune) : `Commune ${insee.trim()}`}</strong>
      {#if commune?.departement.name}<span class="muted">{commune.departement.name} · {commune.region.name}</span>{/if}
      {#if auto}<span class="muted" data-testid={`${testid}.auto`}>Rempli depuis la position</span>{/if}
    </div>
  {/if}
  {#if differs}
    <div class="row">
      {#if differs.commune.insee !== insee.trim().toUpperCase()}<span class="muted">La position est dans {communeLabel(differs.commune)}</span>{/if}
      <Button size="sm" onclick={onfill} testid={`${testid}.fill`}>Remplir depuis la position</Button>
    </div>
  {/if}
  {#if outOfArea}
    <Banner tone="info" testid={`${testid}.out_of_area`}>Position hors de la zone couverte hors ligne (Meurthe-et-Moselle, Meuse, Vosges et alentours) : renseignez la commune et le lieu-dit à la main.</Banner>
    <div class="row">
      <Button size="sm" loading={searching} onclick={ononline} testid={`${testid}.online`}>Rechercher en ligne</Button>
      <span class="muted">Envoie la position arrondie à environ 100 m à geo.api.gouv.fr et à l’IGN, seulement quand vous cliquez.</span>
    </div>
    {#if error}<p class="error" role="alert" data-testid={`${testid}.online_error`}>{error}</p>{/if}
  {/if}
</div>

<style>
  .place {
    display: grid;
    gap: var(--space-2);
  }
  .place:empty {
    display: none;
  }
  .commune {
    display: grid;
    gap: 2px;
    font: var(--text-sm);
  }
  .row {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: var(--space-2);
  }
  .muted {
    color: var(--text-muted);
    font: var(--text-xs);
  }
  .error {
    margin: 0;
    color: var(--danger);
    font: var(--text-xs);
  }
</style>
