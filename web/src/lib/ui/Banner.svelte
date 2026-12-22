<script lang="ts">
  import type { Snippet } from 'svelte';
  import CircleAlertIcon from '@lucide/svelte/icons/circle-alert';
  import InfoIcon from '@lucide/svelte/icons/info';
  import TriangleAlertIcon from '@lucide/svelte/icons/triangle-alert';
  import WifiOffIcon from '@lucide/svelte/icons/wifi-off';
  import XIcon from '@lucide/svelte/icons/x';
  import IconButton from './IconButton.svelte';

  let {
    tone = 'info',
    children,
    action,
    ondismiss,
    testid,
  }: {
    tone?: 'info' | 'warning' | 'error' | 'offline';
    children: Snippet;
    action?: Snippet;
    ondismiss?: () => void;
    testid?: string;
  } = $props();

  const Icon = $derived({ info: InfoIcon, warning: TriangleAlertIcon, error: CircleAlertIcon, offline: WifiOffIcon }[tone]);
</script>

<div class={['banner', tone]} role={tone === 'error' ? 'alert' : 'status'} data-testid={testid}>
  <span class="icon"><Icon size={16} strokeWidth={1.75} aria-hidden="true" /></span>
  <div class="text">{@render children()}</div>
  {#if action}<div class="action">{@render action()}</div>{/if}
  {#if ondismiss}
    <IconButton size="sm" icon={XIcon} label="Fermer" onclick={ondismiss} testid={testid ? `${testid}.dismiss` : undefined} />
  {/if}
</div>

<style>
  .banner {
    display: flex;
    align-items: center;
    gap: var(--space-3);
    width: 100%;
    min-height: 40px;
    padding: var(--space-2) var(--space-4);
    border-bottom: 1px solid var(--tone-border);
    background: var(--tone-bg);
    color: var(--text);
    font: var(--text-md);
  }
  .info {
    --tone-bg: var(--info-surface);
    --tone-border: color-mix(in srgb, var(--info) 35%, var(--info-surface));
    --tone-icon: var(--info);
  }
  .warning {
    --tone-bg: var(--warning-surface);
    --tone-border: color-mix(in srgb, var(--warning) 35%, var(--warning-surface));
    --tone-icon: var(--warning);
  }
  .error {
    --tone-bg: var(--danger-surface);
    --tone-border: color-mix(in srgb, var(--danger) 35%, var(--danger-surface));
    --tone-icon: var(--danger);
  }
  .offline {
    --tone-bg: var(--surface-muted);
    --tone-border: var(--border);
    --tone-icon: var(--text-muted);
  }
  .icon {
    display: flex;
    flex: none;
    color: var(--tone-icon);
  }
  .text {
    flex: 1;
    min-width: 0;
  }
  .action {
    flex: none;
  }
</style>
