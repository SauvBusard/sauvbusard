<script lang="ts">
  import { onMount } from 'svelte';
  import { router } from './lib/router.svelte';
  import { ensureSnapshot, snapshot } from './lib/snapshot.svelte';
  import { initFilters } from './lib/filters.svelte';
  import { TID } from './lib/testids';
  import Header from './components/Header.svelte';
  import Footer from './components/Footer.svelte';
  import Dashboard from './pages/Dashboard.svelte';
  import Phenologie from './pages/Phenologie.svelte';
  import Nids from './pages/Nids.svelte';
  import Marques from './pages/Marques.svelte';
  import Sql from './pages/Sql.svelte';
  import Donnees from './pages/Donnees.svelte';

  onMount(() => {
    ensureSnapshot().then(initFilters);
  });
</script>

<Header />
<main class="page">
  {#if snapshot.status === 'error'}
    <div class="card" role="alert" data-testid={TID.app.error}>
      <h1>Données indisponibles</h1>
      <p class="error">{snapshot.error}</p>
      <p class="muted">Le snapshot public n'a pas pu être chargé depuis {snapshot.baseUrl}.</p>
    </div>
  {:else if snapshot.status !== 'ready'}
    <p class="muted" role="status" data-testid={TID.app.loading}>Chargement des données…</p>
  {:else if router.route === 'dashboard'}
    <Dashboard />
  {:else if router.route === 'phenologie'}
    <Phenologie />
  {:else if router.route === 'nids'}
    <Nids />
  {:else if router.route === 'marques'}
    <Marques />
  {:else if router.route === 'sql'}
    <Sql />
  {:else if router.route === 'donnees'}
    <Donnees />
  {:else}
    <h1>Page introuvable</h1>
  {/if}
</main>
<Footer />

<style>
  main {
    min-height: 60vh;
  }
</style>
