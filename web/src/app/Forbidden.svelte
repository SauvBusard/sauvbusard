<script lang="ts">
  import LockIcon from '@lucide/svelte/icons/lock';
  import EmptyState from '../lib/ui/EmptyState.svelte';
  import Button from '../lib/ui/Button.svelte';
  import { href } from './router.svelte';
  import { SHELL } from './testids';
</script>

<div class="state">
  <EmptyState
    heading
    icon={LockIcon}
    title="Accès réservé aux administrateurs"
    text="Votre compte n’a pas le rôle d’administrateur. Demandez-le à un administrateur de l’association si vous en avez besoin."
    testid={SHELL.forbidden}
  >
    {#snippet action()}<Button href={href('/carte')}>Retour à la carte</Button>{/snippet}
  </EmptyState>
</div>

<style>
  .state {
    padding-inline: calc(var(--gutter) - var(--space-4));
  }
</style>
