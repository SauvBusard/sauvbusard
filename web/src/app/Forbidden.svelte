<script lang="ts">
  import LockIcon from '@lucide/svelte/icons/lock';
  import { href } from './router.svelte';
  import Button from '../lib/ui/Button.svelte';
  import { SHELL } from './testids';
</script>

<section class="state" data-testid={SHELL.forbidden}>
  <LockIcon size={24} strokeWidth={1.75} aria-hidden="true" />
  <h1 tabindex="-1">Accès réservé aux administrateurs</h1>
  <p class="muted">Votre compte n’a pas le rôle d’administrateur. Demandez-le à un administrateur de l’association si vous en avez besoin.</p>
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
