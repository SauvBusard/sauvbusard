<script lang="ts">
  import FileQuestionIcon from '@lucide/svelte/icons/file-question';
  import EmptyState from '../lib/ui/EmptyState.svelte';
  import Button from '../lib/ui/Button.svelte';
  import { href } from './router.svelte';
  import { SHELL } from './testids';
</script>

<EmptyState heading icon={FileQuestionIcon} title="Page introuvable" text="Cette adresse ne correspond à aucune page. Vérifiez-la, ou repartez de la carte." testid={SHELL.notFound}>
  {#snippet action()}<Button variant="primary" href={href('/carte')} testid={SHELL.notFoundMap}>Ouvrir la carte</Button><Button href={href('/')}>Retour à l’accueil</Button>{/snippet}
</EmptyState>
