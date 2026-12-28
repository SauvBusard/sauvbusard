<script lang="ts">
  import type { Snippet } from 'svelte';
  import { config } from '../../app/config';
  import { href } from '../../app/router.svelte';

  let {
    title,
    lead,
    width = 400,
    testid,
    children,
    below,
  }: { title: string; lead?: string; width?: number; testid?: string; children: Snippet; below?: Snippet } = $props();
</script>

<div class="page">
  <div class="band furrow" aria-hidden="true"></div>
  <a class="brand" href={href('/')}>
    <img src={config.publicUrl('logo.svg')} alt="" width="40" height="40" />
    <span>SauvBusard</span>
  </a>
  <main id="contenu" class="card" style:--w="{width}px" data-testid={testid}>
    <h1 tabindex="-1">{title}</h1>
    {#if lead}<p class="lead">{lead}</p>{/if}
    {@render children()}
  </main>
  {#if below}<div class="below" style:--w="{width}px">{@render below()}</div>{/if}
  <p class="slogan">Recenser les busards, suivre leurs nids, protéger les nichées.</p>
</div>

<style>
  .page {
    position: relative;
    min-height: 100vh;
    display: flex;
    flex-direction: column;
    align-items: center;
    padding: 12vh var(--space-4) var(--space-8);
    background: var(--canvas);
  }
  .band {
    position: absolute;
    inset: 0 0 auto 0;
    height: 160px;
    mask-image: linear-gradient(to bottom, var(--text), transparent);
    pointer-events: none;
  }
  .brand {
    position: relative;
  }
  .slogan {
    margin-top: var(--space-8);
    max-width: 40ch;
    color: var(--text-muted);
    font: var(--text-sm);
    text-align: center;
    text-wrap: balance;
  }
  .brand {
    display: inline-flex;
    align-items: center;
    gap: var(--space-2);
    margin-bottom: var(--space-6);
    color: var(--text);
    font: var(--title-sm);
    text-decoration: none;
  }
  .brand img {
    border-radius: 50%;
  }
  .card {
    width: min(var(--w), 100%);
    padding: var(--space-8);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
    box-shadow: var(--shadow-1);
  }
  .card:focus {
    outline: none;
  }
  h1 {
    font: var(--title-md);
  }
  h1:focus {
    outline: none;
  }
  .lead {
    margin-top: var(--space-1);
    color: var(--text-muted);
  }
  .card > :global(form),
  .card > :global(.content) {
    margin-top: var(--space-6);
  }
  .below {
    width: min(var(--w), 100%);
    margin-top: var(--space-4);
    text-align: center;
    color: var(--text-muted);
    font: var(--text-sm);
  }
  @media (max-width: 767px) {
    .page {
      padding-top: var(--space-8);
    }
    .card {
      padding: var(--space-6) var(--space-4);
    }
  }
</style>
