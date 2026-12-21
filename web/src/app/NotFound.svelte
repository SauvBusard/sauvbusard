<script lang="ts">
  import FileQuestionIcon from '@lucide/svelte/icons/file-question';
  import EmptyState from '../lib/ui/EmptyState.svelte';
  import Button from '../lib/ui/Button.svelte';
  import { href } from './router.svelte';
  import { SHELL } from './testids';
</script>

<div class="state">
  <EmptyState heading icon={FileQuestionIcon} title="Cet élément n’existe pas ou a été supprimé." text="Vérifiez l’adresse, ou repartez d’une liste." testid={SHELL.notFound}>
    {#snippet action()}<Button href={href('/')}>Retour à l’accueil</Button>{/snippet}
  </EmptyState>
</div>

<style>
  .state {
    padding-inline: calc(var(--gutter) - var(--space-4));
  }
</style>
