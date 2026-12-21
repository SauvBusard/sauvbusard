<script lang="ts">
  import LockIcon from '@lucide/svelte/icons/lock';
  import { href } from './router.svelte';
  import Button from '../lib/ui/Button.svelte';
  import { SHELL } from './testids';
</script>

<section class="state" data-testid={SHELL.forbidden}>
  <LockIcon size={24} strokeWidth={1.75} aria-hidden="true" />
  <h1 tabindex="-1">Accès refusé</h1>
  <p class="muted">Cette page est réservée aux administrateurs.</p>
  <Button href={href('/carte')}>Retour à la carte</Button>
</section>

<style>
  .state {
    display: grid;
    justify-items: start;
    gap: var(--space-3);
    max-width: 560px;
    padding: var(--space-12) var(--gutter);
  }
  .state :global(svg) {
    color: var(--text-muted);
  }
</style>
