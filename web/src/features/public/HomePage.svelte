<script lang="ts">
  import ArrowRightIcon from '@lucide/svelte/icons/arrow-right';
  import LockIcon from '@lucide/svelte/icons/lock';
  import SmartphoneIcon from '@lucide/svelte/icons/smartphone';
  import { config } from '../../app/config';
  import { layout } from '../../app/layout.svelte';
  import { href } from '../../app/router.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Footer from './Footer.svelte';
  import { TID } from './testids';

  const slogan = 'Recenser les busards, suivre leurs nids, protéger les nichées.';
  const installUrl = `${config.pagesUrl}/`;
  const nav = [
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
          Bénévoles et responsables de secteur suivent les busards cendrés, <span class="nowrap">Saint-Martin</span> et des roseaux, localisent leurs nids et les protègent avant la moisson.
          L’analyse des données du suivi est réservée aux membres inscrits et validés par l’association.
        </p>
        <div class="cta">
          {#if layout.phone}
            <Button variant="primary" icon={SmartphoneIcon} href={installUrl} testid={TID.home.install}>Installer l’application</Button>
            <Button variant="secondary" href={href('/connexion?suite=%2Fcarte')} testid={TID.home.workspace}>Ouvrir l’espace de travail</Button>
          {:else}
            <Button variant="primary" iconEnd={ArrowRightIcon} href={href('/connexion?suite=%2Fcarte')} testid={TID.home.workspace}>Ouvrir l’espace de travail</Button>
          {/if}
          <Button variant="secondary" href={href('/inscription')} testid={TID.home.register}>Créer un compte</Button>
        </div>
      </div>
      <div class="emblem furrow" data-testid={TID.home.emblem}>
        <svg class="flight" viewBox="0 0 400 120" preserveAspectRatio="none" aria-hidden="true">
          <path d="M0 96 C 90 96, 150 30, 200 30 S 320 80, 400 20" fill="none" vector-effect="non-scaling-stroke" />
        </svg>
        <img src={config.publicUrl('logo.svg')} alt="" width="168" height="168" />
        <p class="slogan">{slogan}</p>
      </div>
    </section>

    <section class="figures" aria-label="Accès réservé et application mobile">
      <aside class="members" data-testid={TID.home.members}>
        <LockIcon size={20} strokeWidth={1.75} aria-hidden="true" />
        <div>
          <h2>Espace réservé aux membres</h2>
          <p>
            La saisie, la carte, les nids et l’analyse des données demandent un compte validé par un administrateur de l’association. Les localisations de nids
            ne sont jamais diffusées publiquement.
          </p>
        </div>
      </aside>
      <aside class="apps">
        <SmartphoneIcon size={20} strokeWidth={1.75} aria-hidden="true" />
        <div>
          <h2>Sur le terrain : l’application mobile</h2>
          <p>Saisie hors ligne, photos, fiche de nid. Android (Google Play, Obtainium) et iOS (App Store, SideStore).</p>
          <a href={installUrl} data-testid={TID.home.installLink}>Installer l’application</a>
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
    padding: 0 max(var(--space-6), calc((100% - 1392px) / 2 + var(--space-6)));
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
  .emblem {
    position: relative;
    display: grid;
    justify-items: center;
    align-content: center;
    gap: var(--space-4);
    min-height: 360px;
    padding: var(--space-8) var(--space-6);
    overflow: hidden;
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background-color: var(--surface);
  }
  .emblem img {
    position: relative;
    border-radius: 50%;
    box-shadow: 0 0 0 6px var(--surface);
  }
  .flight {
    position: absolute;
    inset: auto 0 var(--space-8) 0;
    width: 100%;
    height: 120px;
  }
  .flight path {
    stroke: var(--accent);
    stroke-width: 1.5;
  }
  .slogan {
    position: relative;
    max-width: 28ch;
    padding: var(--space-1) var(--space-3);
    border-radius: var(--radius-control);
    background: var(--surface);
    font: var(--title-md);
    text-align: center;
    text-wrap: balance;
  }
  .figures {
    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: var(--space-4);
    margin-top: var(--space-6);
  }
  .members,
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
  .members :global(svg),
  .apps :global(svg) {
    flex: none;
    color: var(--primary);
  }
  .members h2,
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
    .hero {
      grid-template-columns: 1fr;
    }
    .emblem {
      min-height: 280px;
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
    .emblem {
      display: none;
    }
    .figures {
      grid-template-columns: 1fr;
    }
    h1 {
      font: var(--title-lg);
    }
  }
</style>
