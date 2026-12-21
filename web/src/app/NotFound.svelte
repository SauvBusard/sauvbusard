<script lang="ts">
  import Button from '../lib/ui/Button.svelte';
  import { href } from './router.svelte';
  import { SHELL } from './testids';
</script>

<section class="state" data-testid={SHELL.notFound}>
  <p class="code tnum">404</p>
  <h1 tabindex="-1">Cet élément n’existe pas ou a été supprimé.</h1>
  <p class="muted">Vérifiez l’adresse, ou repartez d’une liste.</p>
  <Button href={href('/')}>Retour à l’accueil</Button>
</section>

<style>
  .state {
    display: grid;
    justify-items: start;
    gap: var(--space-3);
    max-width: 560px;
    padding: var(--space-12) var(--gutter);
  }
  .code {
    font: var(--title-lg);
    color: var(--text-muted);
  }
</style>
