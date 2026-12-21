<script lang="ts">
  import { onMount } from 'svelte';
  import { config } from '../../app/config';
  import { fetchLegal, type Legal } from './legal';
  import { TID } from './testids';

  let legal = $state<Legal | null>(null);
  let logoOk = $state(true);

  onMount(async () => {
    legal = await fetchLegal(config.publicUrl('legal.json'));
  });
</script>

<footer data-testid={TID.legal.footer}>
  <div class="inner">
    <div class="text">
      <p>
        Données ouvertes sous licence
        <a href="https://opendatacommons.org/licenses/odbl/1-0/" rel="noreferrer">ODbL 1.0</a>, attribution « Contributeurs SauvBusard ».
        Code source sous licence MIT :
        <a href={config.codeUrl} rel="noreferrer">{config.codeUrl.replace('https://', '')}</a>.
      </p>
      <p class="muted">
        Projet mené avec LPO Meurthe-et-Moselle, Meuse, Vosges (association locale LPO). Fond de carte :
        <a href="https://openfreemap.org" rel="noreferrer">OpenFreeMap</a>, données © contributeurs
        <a href="https://www.openstreetmap.org/copyright" rel="noreferrer">OpenStreetMap</a>.
      </p>
      {#if legal}
        <p data-testid={TID.legal.footerContact}>
          Responsable du traitement : {legal.dataController}. Contact données personnelles :
          <a href={`mailto:${legal.contactEmail}`}>{legal.contactEmail}</a>.
        </p>
      {/if}
    </div>
    {#if logoOk}
      <img
        src={config.publicUrl('partners/lpo-54-55-88.png')}
        alt="LPO Meurthe-et-Moselle, Meuse, Vosges"
        width="275"
        height="126"
        data-testid={TID.legal.footerPartnerLogo}
        onerror={() => (logoOk = false)}
      />
    {/if}
  </div>
</footer>

<style>
  footer {
    border-top: 1px solid var(--border);
    background: var(--surface);
    margin-top: 2rem;
    font-size: 0.9rem;
  }
  .inner {
    max-width: 1200px;
    margin: 0 auto;
    padding: 1rem;
    display: flex;
    flex-wrap: wrap;
    gap: 1rem 2rem;
    align-items: center;
    justify-content: space-between;
  }
  .text {
    flex: 1 1 420px;
  }
  p {
    margin: 0 0 0.4rem;
  }
  img {
    max-width: 100%;
    height: auto;
    background: #fff;
    border-radius: 6px;
  }
</style>
