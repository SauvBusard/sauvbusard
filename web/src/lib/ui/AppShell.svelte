<script lang="ts">
  import type { Snippet } from 'svelte';

  let {
    sidebar,
    topbar,
    banners,
    panel,
    children,
  }: { sidebar?: Snippet; topbar: Snippet; banners?: Snippet; panel?: Snippet; children: Snippet } = $props();
</script>

<a class="skip" href="#contenu" data-testid="topbar.skip_link">Aller au contenu</a>
<div class={['shell', { 'no-sidebar': !sidebar }]}>
  {#if sidebar}<div class="side">{@render sidebar()}</div>{/if}
  <div class="column">
    {@render topbar()}
    {@render banners?.()}
    <div class="work">
      <main id="contenu" tabindex="-1">{@render children()}</main>
      {@render panel?.()}
    </div>
  </div>
</div>

<style>
  .skip {
    position: fixed;
    top: var(--space-2);
    left: var(--space-2);
    z-index: 100;
    padding: var(--space-2) var(--space-3);
    border-radius: var(--radius-control);
    background: var(--primary-fill);
    color: var(--on-primary);
    font-weight: 600;
    transform: translateY(-200%);
  }
  .skip:focus {
    transform: none;
  }
  .shell {
    display: grid;
    grid-template-columns: auto 1fr;
    height: 100vh;
    height: 100dvh;
    position: relative;
    overflow: clip;
  }
  .no-sidebar {
    grid-template-columns: 1fr;
  }
  .side {
    min-height: 0;
  }
  .column {
    display: flex;
    flex-direction: column;
    min-width: 0;
    min-height: 0;
  }
  .work {
    flex: 1;
    display: flex;
    min-height: 0;
  }
  main {
    position: relative;
    flex: 1;
    min-width: 0;
    overflow: auto;
  }
  main:focus {
    outline: none;
  }
</style>
