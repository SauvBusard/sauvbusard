<script lang="ts">
  import CheckIcon from '@lucide/svelte/icons/check';
  import XIcon from '@lucide/svelte/icons/x';
  import { onMount } from 'svelte';
  import { config } from '../../app/config';
  import Button from '../../lib/ui/Button.svelte';
  import IconButton from '../../lib/ui/IconButton.svelte';
  import Kbd from '../../lib/ui/Kbd.svelte';
  import type { ChapterDef } from './chapters';
  import { TOUR } from './testids';

  let {
    variant,
    name,
    fresh = [],
    onstart,
    onlater,
    onall,
  }: {
    variant: 'member' | 'pending' | 'news';
    name: string;
    fresh?: ChapterDef[];
    onstart: () => void;
    onlater: () => void;
    onall: () => void;
  } = $props();

  const id = $props.id();
  let card = $state<HTMLElement>();

  onMount(() => {
    const active = document.activeElement;
    const idle = !active || active === document.body || active.matches('h1, main');
    if (idle) card?.querySelector<HTMLElement>('[data-autofocus] button, button[data-autofocus]')?.focus({ preventScroll: true });
  });
</script>

<div
  bind:this={card}
  class="welcome"
  tabindex="-1"
  role="dialog"
  aria-modal="false"
  aria-labelledby="{id}-title"
  aria-describedby="{id}-desc"
  data-testid={TOUR.welcome}
  data-variant={variant}
  onkeydown={(e) => {
    if (e.key === 'Escape') {
      e.stopPropagation();
      onlater();
    }
  }}
>
  <header>
    <img src={config.publicUrl('logo.svg')} alt="" width="28" height="28" />
    <span class="eyebrow">{variant === 'news' ? 'Nouveau dans l’aide' : 'Bienvenue'}</span>
    <IconButton icon={XIcon} label="Fermer" shortcut="Escape" size="sm" tooltip="left" onclick={onlater} />
  </header>

  {#if variant === 'member'}
    <h2 id="{id}-title">Bienvenue, {name}</h2>
    <p id="{id}-desc">Votre compte est validé : la carte, les nids et l’analyse vous sont ouverts. Ces données sont réservées aux membres, car un nid repéré peut être détruit.</p>
    <p class="lead">Une visite de deux minutes, sur les vraies pages :</p>
    <ul class="chips">
      <li>Barre latérale</li>
      <li>Palette <Kbd keys="Mod+K" /></li>
      <li>Raccourcis <Kbd keys="?" /></li>
      <li>Préférences</li>
    </ul>
  {:else if variant === 'pending'}
    <h2 id="{id}-title">Bienvenue, {name}</h2>
    <p id="{id}-desc">Votre inscription est reçue. Voici la suite :</p>
    <ol class="next">
      <li class="done"><span class="mark"><CheckIcon size={12} strokeWidth={2.5} aria-hidden="true" /></span><span><strong>Compte créé</strong></span></li>
      <li class="now"><span class="mark">2</span><span><strong>Vérification par un administrateur</strong>Il contrôle votre carte d’adhérent LPO et votre présentation.</span></li>
      <li><span class="mark">3</span><span><strong>Accès aux données</strong>La carte, les nids, l’analyse et les exports s’ouvrent à la validation : ils sont réservés aux membres, car un nid repéré peut être détruit.</span></li>
    </ol>
  {:else}
    <h2 id="{id}-title">De nouveaux tutoriels</h2>
    <p id="{id}-desc">Ils couvrent ce qui a changé depuis votre dernière visite :</p>
    <ul class="news">
      {#each fresh as c (c.id)}<li><c.icon size={14} strokeWidth={1.75} aria-hidden="true" />{c.title}</li>{/each}
    </ul>
  {/if}

  <footer>
    <span data-autofocus>
      <Button variant="primary" size="sm" onclick={onstart} testid={TOUR.welcomeStart}>
        {variant === 'member' ? 'Commencer la visite' : variant === 'pending' ? 'Visiter mon compte' : 'Voir'}
      </Button>
    </span>
    <Button size="sm" onclick={onlater} testid={TOUR.welcomeLater}>{variant === 'pending' ? 'Compris' : 'Plus tard'}</Button>
    <button type="button" class="all" onclick={onall} data-testid={TOUR.welcomeAll}>Tous les tutoriels <Kbd keys="h" /></button>
  </footer>
</div>

<style>
  .welcome {
    position: fixed;
    right: var(--space-6);
    bottom: var(--space-6);
    z-index: 60;
    width: min(400px, calc(100vw - 32px));
    max-height: calc(100vh - var(--topbar-height) - 48px);
    overflow: auto;
    display: grid;
    gap: var(--space-3);
    padding: var(--space-4) var(--space-4) var(--space-4) var(--space-6);
    border: 1px solid var(--border);
    border-left: 4px solid var(--primary);
    border-radius: var(--radius-card);
    background: var(--surface-raised);
    box-shadow: var(--shadow-3);
    animation: rise var(--dur-dialog) var(--ease);
  }
  header {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    margin-right: calc(-1 * var(--space-2));
  }
  header img {
    border-radius: 50%;
  }
  .eyebrow {
    flex: 1;
    color: var(--text-muted);
    font: 600 0.6875rem/1rem var(--font-sans);
    letter-spacing: 0.06em;
    text-transform: uppercase;
  }
  h2 {
    font: var(--title-md);
  }
  p {
    margin: 0;
  }
  .lead {
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .chips {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2);
    margin: calc(-1 * var(--space-1)) 0 0;
    padding: 0;
    list-style: none;
  }
  .chips li {
    display: inline-flex;
    align-items: center;
    gap: var(--space-1);
    height: 28px;
    padding: 0 var(--space-2);
    border: 1px solid var(--border);
    border-radius: var(--radius-pill);
    background: var(--surface);
    font: var(--text-sm);
  }
  .next {
    display: grid;
    gap: var(--space-3);
    margin: 0;
    padding: 0;
    list-style: none;
  }
  .next li {
    display: grid;
    grid-template-columns: 24px 1fr;
    gap: var(--space-3);
    align-items: start;
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .next strong {
    display: block;
    color: var(--text);
    font: 600 0.875rem/1.25rem var(--font-sans);
  }
  .mark {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    width: 24px;
    height: 24px;
    border: 1px solid var(--control-border);
    border-radius: 50%;
    color: var(--text-muted);
    font: 600 0.75rem/1 var(--font-sans);
  }
  .done .mark {
    border-color: var(--primary-fill);
    background: var(--primary-fill);
    color: var(--on-primary);
  }
  .now .mark {
    border: 2px solid var(--accent);
    color: var(--text);
  }
  .news {
    display: grid;
    gap: var(--space-1);
    margin: 0;
    padding: 0;
    list-style: none;
  }
  .news li {
    display: flex;
    align-items: center;
    gap: var(--space-2);
  }
  footer {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: var(--space-2);
    margin-top: var(--space-1);
  }
  .all {
    margin-left: auto;
    display: inline-flex;
    align-items: center;
    gap: var(--space-2);
    padding: 0;
    border: 0;
    background: none;
    color: var(--primary);
    font: 500 0.8125rem/1.125rem var(--font-sans);
    cursor: pointer;
  }
  .all:hover {
    text-decoration: underline;
  }
  @keyframes rise {
    from {
      opacity: 0;
      transform: translateY(8px);
    }
  }
</style>
