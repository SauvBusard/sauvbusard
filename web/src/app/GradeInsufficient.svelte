<script lang="ts">
  import LockIcon from '@lucide/svelte/icons/lock';
  import EmptyState from '../lib/ui/EmptyState.svelte';
  import Button from '../lib/ui/Button.svelte';
  import { GRADE_REQUIRED_TITLE } from '../lib/session/grade-texts';
  import { GRADE_LABEL } from '../lib/session/grades';
  import type { Role } from '../lib/session/types';
  import { href } from './router.svelte';
  import { SHELL } from './testids';

  let { required, current }: { required: Role; current: Role } = $props();
</script>

<EmptyState
  heading
  icon={LockIcon}
  title={GRADE_REQUIRED_TITLE[required]}
  text="Cette page demande le grade « {GRADE_LABEL[required]} » ; votre grade est « {GRADE_LABEL[current]} ». Demandez à un administrateur de l’association si vous en avez besoin."
  testid={SHELL.gradeInsufficient}
>
  {#snippet action()}<Button href={href('/carte')}>Retour à la carte</Button>{/snippet}
</EmptyState>
