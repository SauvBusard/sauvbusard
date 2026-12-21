<script lang="ts">
  import { config } from '../lib/config';
  import { href, navigate, router } from '../lib/router.svelte';
  import type { RouteName } from '../lib/routes';
  import { TID } from '../lib/testids';

  const links: { id: RouteName; label: string; tid: string }[] = [
    { id: 'dashboard', label: 'Tableau de bord', tid: TID.nav.dashboard },
    { id: 'phenologie', label: 'Phénologie', tid: TID.nav.phenologie },
    { id: 'nids', label: 'Nids', tid: TID.nav.nids },
    { id: 'marques', label: 'Marques', tid: TID.nav.marques },
    { id: 'sql', label: 'SQL', tid: TID.nav.sql },
    { id: 'donnees', label: 'Données', tid: TID.nav.donnees },
  ];

  function go(event: MouseEvent, id: RouteName) {
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.button !== 0) return;
    event.preventDefault();
    navigate(id);
  }
</script>

<header>
  <div class="bar">
    <a class="brand" href={href('dashboard')} onclick={(e) => go(e, 'dashboard')}
      ><img src={config.publicUrl('logo.svg')} alt="" width="40" height="40" />SauvBusard <span>analyse</span></a
    >
    <nav aria-label="Navigation principale">
      {#each links as link (link.id)}
        <a
          href={href(link.id)}
          data-testid={link.tid}
          aria-current={router.route === link.id ? 'page' : undefined}
          onclick={(e) => go(e, link.id)}>{link.label}</a
        >
      {/each}
    </nav>
  </div>
</header>

<style>
  header {
    background: var(--brand);
    color: var(--brand-text);
    border-bottom: 3px solid var(--gold);
  }
  .bar {
    max-width: 1200px;
    margin: 0 auto;
    padding: 0.5rem 1rem;
    display: flex;
    flex-wrap: wrap;
    gap: 0.5rem 1.5rem;
    align-items: center;
  }
  .brand {
    font-weight: 700;
    font-size: 1.15rem;
    text-decoration: none;
    color: var(--brand-text);
    display: inline-flex;
    align-items: center;
    gap: 0.6rem;
  }
  .brand img {
    border-radius: 50%;
  }
  .brand span {
    font-weight: 400;
    opacity: 0.85;
  }
  nav {
    display: flex;
    flex-wrap: wrap;
    gap: 0.25rem;
  }
  nav a {
    padding: 0.35rem 0.75rem;
    border-radius: 8px;
    text-decoration: none;
    color: var(--brand-text);
  }
  nav a:hover {
    background: rgb(255 255 255 / 0.12);
  }
  nav a[aria-current='page'] {
    background: var(--gold);
    color: var(--gold-text);
  }
</style>
