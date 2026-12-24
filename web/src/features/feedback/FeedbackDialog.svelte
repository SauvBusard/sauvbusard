<script lang="ts">
  import ExternalLinkIcon from '@lucide/svelte/icons/external-link';
  import { untrack } from 'svelte';
  import { session } from '../../lib/session/index.svelte';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import RadioGroup from '../../lib/ui/RadioGroup.svelte';
  import TextArea from '../../lib/ui/TextArea.svelte';
  import { feedback } from './bus.svelte';
  import { buildContext } from './context';
  import { CATEGORIES, MAX_DESCRIPTION, MAX_STEPS, PUBLIC_NOTICE, issueUrl, type FeedbackCategory } from './github';
  import { FB } from './testids';

  let category = $state<string>('bug');
  let description = $state('');
  let steps = $state('');
  let error = $state<string | null>(null);

  const names = $derived([session.me?.pseudonym, session.me?.display_name].filter((n): n is string => !!n));

  function reset() {
    category = 'bug';
    description = '';
    steps = '';
    error = null;
  }

  let wasOpen = false;
  $effect(() => {
    if (feedback.open && !wasOpen) untrack(reset);
    wasOpen = feedback.open;
  });

  function open() {
    if (!description.trim()) {
      error = 'Décrivez d’abord le problème ou l’idée.';
      return;
    }
    const context = buildContext(
      {
        version: import.meta.env.VITE_APP_VERSION ?? 'dev',
        userAgent: navigator.userAgent,
        platformHint: (navigator as Navigator & { userAgentData?: { platform?: string } }).userAgentData?.platform ?? null,
        route: feedback.route,
      },
      names,
    );
    const target = issueUrl({ category: category as FeedbackCategory, description, steps, context, names });
    if (!window.open(target, '_blank', 'noopener,noreferrer')) {
      error = 'Le navigateur a bloqué l’ouverture de GitHub : autorisez les fenêtres pour ce site.';
      return;
    }
    feedback.open = false;
  }
</script>

<Dialog bind:open={feedback.open} title="Signaler un problème ou donner un avis" description="Le ticket s’ouvre sur GitHub avec votre propre compte." width={640} testid={FB.dialog}>
  <div class="form">
    <RadioGroup label="Catégorie" bind:value={category} options={CATEGORIES} testid={FB.category} />
    <TextArea label="Que se passe-t-il ?" bind:value={description} required rows={5} maxlength={MAX_DESCRIPTION} testid={FB.description} data-autofocus />
    <TextArea label="Étapes pour reproduire (facultatif)" bind:value={steps} rows={3} maxlength={MAX_STEPS} testid={FB.steps} />
    <p class="public" data-testid={FB.publicNotice}>{PUBLIC_NOTICE}</p>
    {#if error}<Banner tone="error" testid={FB.error}>{error}</Banner>{/if}
  </div>
  {#snippet footer()}
    <Button variant="quiet" onclick={() => (feedback.open = false)}>Annuler</Button>
    <Button variant="primary" icon={ExternalLinkIcon} onclick={open} testid={FB.send}>Continuer sur GitHub</Button>
  {/snippet}
</Dialog>

<style>
  .form {
    display: grid;
    gap: var(--space-4);
  }
  .public {
    padding: var(--space-3);
    border-radius: var(--radius-card);
    background: var(--warning-surface);
    color: var(--warning-text);
    font-weight: 600;
  }
</style>
