<script lang="ts">
  import type { FeatureCollection } from 'geojson';
  import { onMount } from 'svelte';
  import ArrowRightIcon from '@lucide/svelte/icons/arrow-right';
  import SmartphoneIcon from '@lucide/svelte/icons/smartphone';
  import { config } from '../../app/config';
  import { href } from '../../app/router.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import { formatDate, formatInt } from '../../lib/ui/format';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import Tile from '../../lib/ui/Tile.svelte';
  import Footer from './Footer.svelte';
  import HomeMap from './HomeMap.svelte';
  import { computeHomeStats, parseCsv, type HomeStats } from './homeStats';
  import { TID } from './testids';

  let stats = $state<HomeStats | null>(null);
  let geo = $state<FeatureCollection | null>(null);
  let generatedAt = $state<string | null>(null);
  let gridKm = $state(5);
  let failed = $state(false);

  onMount(async () => {
    const base = config.snapshotUrl();
    const get = (file: string) => fetch(new URL(file, base)).then((r) => (r.ok ? r : Promise.reject(new Error(file))));
    try {
      const [manifest, obs, nests, deps] = await Promise.all([
        get('manifest.json').then((r) => r.json()),
        get('observations.csv').then((r) => r.text()),
        get('nests.csv').then((r) => r.text()),
        get('departements.geojson').then((r) => r.json()),
      ]);
      generatedAt = manifest.generated_at ?? null;
      gridKm = Math.round((manifest.blur_grid_m ?? 5000) / 1000);
      stats = computeHomeStats(parseCsv(obs), parseCsv(nests), manifest.blur_grid_m ?? 5000);
      geo = deps;
    } catch {
      failed = true;
    }
  });

  const nav = [
    { path: '/analyse', label: 'Explorer les données' },
    { path: '/sql', label: 'Atelier SQL' },
    { path: '/donnees', label: 'Données ouvertes' },
    { path: '/regles', label: 'Règles' },
    { path: '/a-propos', label: 'À propos' },
  ];
</script>

<div class="home" data-testid={TID.home.screen}>
  <a class="skip" href="#contenu" data-testid="topbar.skip_link">Aller au contenu</a>
  <header class="bar">
    <a class="brand" href={href('/')}>
      <img src={config.publicUrl('logo.svg')} alt="" width="28" height="28" />
      <span>SauvBusard</span>
    </a>
    <nav aria-label="Navigation principale">
      {#each nav as item (item.path)}<a href={href(item.path)}>{item.label}</a>{/each}
    </nav>
    <Button variant="secondary" size="sm" href={href('/connexion')} testid={TID.home.login}>Se connecter</Button>
  </header>

  <main id="contenu" tabindex="-1">
    <section class="hero">
      <div class="pitch">
        <p class="eyebrow">LPO Meurthe-et-Moselle, Meuse, Vosges</p>
        <h1>Protéger les nids de busards dans les cultures</h1>
        <p class="lead">
          Bénévoles et coordinateurs suivent les busards cendrés, <span class="nowrap">Saint-Martin</span> et des roseaux, localisent leurs nids et les protègent avant la moisson.
          Les données du suivi sont ouvertes, floutées sur une maille de {gridKm}&nbsp;km.
        </p>
        <div class="cta">
          <Button variant="primary" iconEnd={ArrowRightIcon} href={href('/analyse')} testid={TID.home.explore}>Explorer les données</Button>
          <Button variant="secondary" href={href('/connexion?suite=%2Fcarte')} testid={TID.home.workspace}>Ouvrir l’espace de travail</Button>
        </div>
        <p class="meta" data-testid={TID.home.snapshotDate}>
          {#if stats}Saison {stats.season ?? '–'} · données du {formatDate(generatedAt)}{:else if failed}Données momentanément indisponibles{:else}Chargement des
            données…{/if}
        </p>
      </div>
      <div class="visual">
        {#if stats}
          <HomeMap {geo} byDepartement={stats.byDepartement} cells={stats.cells} {gridKm} season={stats.season} />
        {:else}
          <div class="map-skel"><Skeleton variant="block" height="100%" label="Chargement de la carte" /></div>
        {/if}
      </div>
    </section>

    <section class="figures" aria-label="Chiffres de la saison">
      <div class="tiles">
        <Tile label="Observations" value={stats ? formatInt(stats.observations) : '–'} testid={TID.home.tile('observations')} />
        <Tile label="Nids suivis" value={stats ? formatInt(stats.nestsFollowed) : '–'} testid={TID.home.tile('nests_followed')} />
        <Tile label="Nids réussis" value={stats ? formatInt(stats.nestsSuccess) : '–'} testid={TID.home.tile('nests_success')} />
        <Tile label="Jeunes à l’envol" value={stats ? formatInt(stats.fledgedTotal) : '–'} testid={TID.home.tile('fledged_total')} />
      </div>
      <aside class="apps">
        <SmartphoneIcon size={20} strokeWidth={1.75} aria-hidden="true" />
        <div>
          <h2>Sur le terrain : l’application mobile</h2>
          <p>Saisie hors ligne, photos, fiche de nid. Android (Google Play, Obtainium) et iOS (App Store, SideStore).</p>
          <a href={href('/a-propos')}>Installer l’application</a>
        </div>
      </aside>
    </section>
  </main>

  <Footer />
</div>

<style>
  .home {
    min-height: 100vh;
    display: flex;
    flex-direction: column;
    background: var(--canvas);
  }
  .skip {
    position: fixed;
    top: var(--space-2);
    left: var(--space-2);
    z-index: 100;
    padding: var(--space-2) var(--space-3);
    border-radius: var(--radius-control);
    background: var(--primary-fill);
    color: var(--on-primary);
    transform: translateY(-200%);
  }
  .skip:focus {
    transform: none;
  }
  .bar {
    display: flex;
    align-items: center;
    gap: var(--space-8);
    height: 56px;
    padding: 0 var(--space-6);
    border-bottom: 1px solid var(--border);
    background: var(--surface);
  }
  .brand {
    display: inline-flex;
    align-items: center;
    gap: var(--space-2);
    color: var(--text);
    font: var(--title-sm);
    text-decoration: none;
  }
  .brand img {
    border-radius: 50%;
  }
  nav {
    flex: 1;
    display: flex;
    gap: var(--space-1);
  }
  nav a {
    padding: var(--space-1) var(--space-3);
    border-radius: var(--radius-control);
    color: var(--text);
    text-decoration: none;
    font-weight: 500;
  }
  nav a:hover {
    background: var(--hover);
  }
  main {
    flex: 1;
    width: 100%;
    max-width: 1392px;
    margin: 0 auto;
    padding: var(--space-12) var(--space-6) var(--space-16);
  }
  main:focus {
    outline: none;
  }
  .hero {
    display: grid;
    grid-template-columns: minmax(0, 5fr) minmax(0, 7fr);
    gap: var(--space-12);
    align-items: center;
  }
  .pitch {
    display: grid;
    gap: var(--space-4);
    align-content: start;
  }
  .eyebrow {
    font: 600 0.75rem/1rem var(--font-sans);
    letter-spacing: 0.08em;
    text-transform: uppercase;
    color: var(--primary);
  }
  h1 {
    font: var(--display);
    letter-spacing: -0.015em;
    max-width: 16ch;
  }
  .lead {
    font: var(--text-lg);
    color: var(--text-muted);
    max-width: 52ch;
  }
  .cta {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-3);
    margin-top: var(--space-2);
  }
  .meta {
    font: var(--text-sm);
    color: var(--text-muted);
  }
  .map-skel {
    aspect-ratio: 640 / 430;
  }
  .figures {
    display: grid;
    grid-template-columns: minmax(0, 8fr) minmax(0, 4fr);
    gap: var(--space-6);
    margin-top: var(--space-12);
    align-items: stretch;
  }
  .tiles {
    display: grid;
    grid-template-columns: repeat(4, minmax(0, 1fr));
    gap: var(--space-4);
  }
  .apps {
    display: flex;
    gap: var(--space-3);
    padding: var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface-muted);
    font: var(--text-sm);
    color: var(--text-muted);
  }
  .apps :global(svg) {
    flex: none;
    color: var(--primary);
  }
  .apps h2 {
    color: var(--text);
    font: var(--title-sm);
    font-size: 0.875rem;
    margin-bottom: var(--space-1);
  }
  .apps a {
    display: inline-block;
    margin-top: var(--space-2);
  }
  @media (max-width: 1279px) {
    .hero,
    .figures {
      grid-template-columns: 1fr;
    }
    h1 {
      max-width: 22ch;
    }
  }
  @media (max-width: 767px) {
    .bar {
      gap: var(--space-3);
      padding: 0 var(--space-4);
    }
    nav {
      display: none;
    }
    .bar :global(.btn) {
      margin-left: auto;
    }
    main {
      padding: var(--space-8) var(--space-4);
    }
    h1 {
      font: var(--title-lg);
    }
    .tiles {
      grid-template-columns: 1fr 1fr;
    }
  }
</style>
