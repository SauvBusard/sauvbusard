<script lang="ts">
  import type { Component } from 'svelte';
  import SidePanel from '../lib/ui/SidePanel.svelte';
  import { closePanel, panel } from './panel';
  import { PANELS } from './panels';
  import { SHELL } from './testids';

  let { modal = false }: { modal?: boolean } = $props();

  const TITLES = { observation: 'Observation', nest: 'Nid', user: 'Utilisateur', media: 'Média' };
  let Body = $state<Component<{ id: string }> | null>(null);
  let width = $state(Number(localStorage.getItem('sb.u.panel_width')) || 480);

  $effect(() => {
    const target = panel.target;
    Body = null;
    if (!target) return;
    PANELS[target.kind]
      .load()
      .then((m) => {
        if (panel.target === target) Body = m.default;
      })
      .catch(() => (Body = null));
  });
</script>

{#if panel.target}
  <SidePanel
    title={`${TITLES[panel.target.kind]} ${panel.target.id.slice(0, 8)}`}
    subtitle={panel.target.kind === 'nest' ? 'Fiche dans le panneau' : undefined}
    bind:width
    {modal}
    testid={SHELL.panel}
    onclose={closePanel}
    onresize={(w) => localStorage.setItem('sb.u.panel_width', String(w))}
  >
    {#if Body}<Body id={panel.target.id} />{/if}
  </SidePanel>
{/if}
