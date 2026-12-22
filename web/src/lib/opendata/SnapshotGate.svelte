<script lang="ts">
  import type { Snippet } from 'svelte';
  import { onMount } from 'svelte';
  import ErrorState from '../ui/ErrorState.svelte';
  import Skeleton from '../ui/Skeleton.svelte';
  import { reloadSnapshot, ensureSnapshot, snapshot } from './snapshot.svelte';
  import { initScope } from './scope.svelte';
  import { href, navigate, router } from '../../app/router.svelte';
  import Button from '../ui/Button.svelte';

  let { children }: { children: Snippet } = $props();

  onMount(() => {
    ensureSnapshot().then(initScope);
  });

  function retry() {
    void reloadSnapshot().then(initScope);
  }

  function login() {
    navigate(`/connexion?suite=${encodeURIComponent(`${router.path}${router.search}`)}&raison=expiree`);
  }

  const title = $derived(
    snapshot.failure === 'inactive' ? 'Accès aux données non autorisé' : snapshot.failure === 'unauthenticated' ? 'Session expirée' : 'Données indisponibles',
  );
  const detail = $derived(snapshot.failure === 'unavailable' && snapshot.failedFile ? ` (${snapshot.failedFile})` : '');
</script>

{#if snapshot.status === 'error'}
  <div class="failed" data-snapshot-failure={snapshot.failure}>
    <ErrorState
      {title}
      message={`${snapshot.error}${detail}`}
      onretry={snapshot.failure === 'inactive' || snapshot.failure === 'unauthenticated' ? undefined : retry}
      testid="app.error"
    />
    {#if snapshot.failure === 'unauthenticated'}
      <Button variant="primary" onclick={login} testid="app.error.login">Se reconnecter</Button>
    {:else if snapshot.failure === 'inactive'}
      <Button href={href('/compte')} testid="app.error.account">Voir mon compte</Button>
    {/if}
  </div>
{:else if snapshot.status !== 'ready'}
  <div class="loading" role="status" aria-live="polite" data-testid="app.loading">
    <span class="sr-only">Chargement des données…</span>
    <Skeleton variant="line" width="260px" />
    <div class="tiles">
      {#each Array(6) as _, i (i)}<Skeleton variant="block" height="92px" />{/each}
    </div>
    <div class="charts">
      <Skeleton variant="block" height="280px" />
      <Skeleton variant="block" height="280px" />
    </div>
    <p class="muted">Chargement de DuckDB et des données…</p>
  </div>
{:else}
  {@render children()}
{/if}

<style>
  .failed {
    display: grid;
    gap: var(--space-4);
    justify-items: start;
  }
  .loading {
    display: grid;
    gap: var(--space-4);
  }
  .tiles {
    display: grid;
    grid-template-columns: repeat(6, minmax(0, 1fr));
    gap: var(--space-3);
  }
  .charts {
    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: var(--space-4);
  }
</style>
