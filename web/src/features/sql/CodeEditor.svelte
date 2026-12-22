<script lang="ts">
  import { onMount, untrack } from 'svelte';
  import { prefs, resolvedTheme } from '../../app/prefs.svelte';
  import type { CompletionNode } from '../../lib/opendata/sqlTools';
  import { snapshot } from '../../lib/opendata/snapshot.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import type { EditorHandle } from './editor';

  let {
    value = '',
    schema,
    onchange,
    onrun,
    handle = $bindable(null),
    testid,
  }: {
    value?: string;
    schema: Record<string, CompletionNode>;
    onchange: (doc: string) => void;
    onrun: (selectionOnly: boolean) => void;
    handle?: EditorHandle | null;
    testid?: string;
  } = $props();

  let host: HTMLDivElement | undefined = $state();
  let ready = $state(false);
  let failed = $state(false);
  let create: typeof import('./editor').createEditor | null = null;
  let observer: MutationObserver | null = null;

  const dark = $derived.by(() => {
    void prefs.theme;
    void prefs.systemDark;
    return resolvedTheme() === 'dark';
  });

  onMount(() => {
    import('./editor')
      .then((m) => {
        create = m.createEditor;
        ready = true;
      })
      .catch(() => (failed = true));
    return () => {
      observer?.disconnect();
      handle?.destroy();
    };
  });

  $effect(() => {
    if (!ready || !host || !create || handle) return;
    const parent = host;
    const make = create;
    untrack(() => {
      handle = make({ parent, doc: value, schema, dark, codes: () => snapshot.catalog?.codes, onChange: onchange, onRun: onrun });
    });
    observer = new MutationObserver(() => {
      host
        ?.querySelectorAll<HTMLElement>('.cm-tooltip-autocomplete:not([data-testid])')
        .forEach((el) => el.setAttribute('data-testid', 'sql.completion'));
    });
    observer.observe(parent, { childList: true, subtree: true });
  });

  $effect(() => {
    const s = schema;
    untrack(() => handle?.setSchema(s));
  });

  $effect(() => {
    const d = dark;
    untrack(() => handle?.setDark(d));
  });
</script>

<div class={['editor', { dark }]} data-testid={testid}>
  <div class="host" bind:this={host}></div>
  {#if !ready && !failed}
    <div class="loading"><Skeleton variant="rows" rows={4} /></div>
  {/if}
  {#if failed}
    <p class="failed" role="alert">L'éditeur n'a pas pu être chargé. Rechargez la page.</p>
  {/if}
</div>

<style>
  .editor {
    position: relative;
    height: 100%;
    min-height: 0;
  }
  .host {
    height: 100%;
  }
  .loading,
  .failed {
    position: absolute;
    inset: 0;
    padding: var(--space-3);
    background: var(--surface);
  }
  .failed {
    color: var(--danger);
  }
  .dark :global(.cm-line span) {
    filter: brightness(1.8) saturate(0.7);
  }
</style>
