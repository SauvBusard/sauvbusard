<script lang="ts">
  import type { Snippet } from 'svelte';
  import ImagePlusIcon from '@lucide/svelte/icons/image-plus';
  import CircleAlertIcon from '@lucide/svelte/icons/circle-alert';
  import PhotoEditor from '../../lib/media/PhotoEditor.svelte';
  import { NO_EDIT, type PhotoEdit } from '../../lib/media/imageEdit';
  import Button from '../../lib/ui/Button.svelte';
  import { CARD_ACCEPT, CARD_TEXT } from './cardLogic';
  import type { CardPrep } from './cardPrep.svelte';

  let {
    prep,
    testid,
    pickTestid = `${testid}.pick`,
    pickLabel = CARD_TEXT.choose,
    dropzone = false,
    disabled = false,
    root = true,
    actions,
  }: {
    prep: CardPrep;
    testid: string;
    pickTestid?: string;
    pickLabel?: string;
    dropzone?: boolean;
    disabled?: boolean;
    root?: boolean;
    actions?: Snippet;
  } = $props();

  let input = $state<HTMLInputElement>();
  let over = $state(false);
  let editOpen = $state(false);
  let editBitmap = $state<ImageBitmap | null>(null);

  const locked = $derived(disabled || prep.phase === 'preparing');

  export function open() {
    input?.click();
  }

  function take(files: FileList | null | undefined) {
    const file = files?.[0];
    if (file && !locked) void prep.pick(file);
  }

  function ondrop(event: DragEvent) {
    event.preventDefault();
    over = false;
    take(event.dataTransfer?.files);
  }

  function ondragover(event: DragEvent) {
    event.preventDefault();
    if (!locked) over = true;
  }

  async function edit() {
    editBitmap = await prep.bitmap();
    if (editBitmap) editOpen = true;
  }

  function edited(next: PhotoEdit) {
    void prep.retouch(next);
  }
</script>

<div class="picker" data-testid={root ? testid : undefined} data-phase={prep.phase}>
  <input
    bind:this={input}
    type="file"
    hidden
    accept={CARD_ACCEPT}
    {disabled}
    data-testid="{testid}.input"
    onchange={(e) => {
      take(e.currentTarget.files);
      e.currentTarget.value = '';
    }}
  />

  {#if prep.phase === 'empty' || prep.phase === 'error'}
    {#if dropzone}
      <div
        class={['zone', { over, invalid: prep.phase === 'error', disabled: locked }]}
        role="group"
        aria-label={CARD_TEXT.label}
        data-testid="{testid}.dropzone"
        {ondrop}
        {ondragover}
        ondragleave={() => (over = false)}
      >
        <ImagePlusIcon size={20} strokeWidth={1.75} aria-hidden="true" />
        <span class="prompt">{CARD_TEXT.dropzone}</span>
        <Button size="sm" disabled={locked} onclick={open} testid={pickTestid}>{pickLabel}</Button>
      </div>
    {:else}
      <div class="row">
        <Button disabled={locked} onclick={open} testid={pickTestid}>{pickLabel}</Button>
      </div>
    {/if}
  {/if}

  <p class="busy" aria-live="polite">
    {#if prep.phase === 'preparing'}<span class="spinner" aria-hidden="true"></span>{CARD_TEXT.preparing}{/if}
  </p>

  {#if prep.phase === 'ready' && prep.previewUrl && prep.prepared}
    <div class="ready">
      <img class="preview" src={prep.previewUrl} alt="Aperçu de votre carte d’adhérent" width={prep.prepared.width} height={prep.prepared.height} data-testid="{testid}.preview" />
      <div class="side">
        <p class="ok">{CARD_TEXT.ready}</p>
        {#if prep.prepared.reducedCompression}<p class="note">Compression réduite sur ce navigateur.</p>{/if}
        <div class="buttons">
          <Button size="sm" {disabled} onclick={edit} testid="{testid}.edit">{CARD_TEXT.edit}</Button>
          <Button size="sm" {disabled} onclick={open} testid="{testid}.change">{CARD_TEXT.change}</Button>
          {#if actions}{@render actions()}{/if}
        </div>
      </div>
    </div>
  {/if}

  {#if prep.phase === 'error' && prep.error}
    <p class="error" role="alert" data-testid="{testid}.error"><CircleAlertIcon size={16} strokeWidth={1.75} aria-hidden="true" />{prep.error}</p>
  {/if}
</div>

<PhotoEditor bind:open={editOpen} bitmap={editBitmap} initial={prep.edit ?? NO_EDIT} ondone={edited} />

<style>
  .picker {
    display: grid;
    gap: var(--space-2);
    min-width: 0;
  }
  .zone {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: center;
    gap: var(--space-2) var(--space-3);
    padding: var(--space-4);
    border: 1px dashed var(--control-border);
    border-radius: var(--radius-card);
    background: var(--surface);
    color: var(--text-muted);
    font: var(--text-md);
    transition:
      background-color var(--dur-fast) var(--ease),
      border-color var(--dur-fast) var(--ease);
  }
  .zone.over {
    border-style: solid;
    border-color: var(--primary);
    background: var(--surface-selected);
    color: var(--text);
  }
  .zone.invalid {
    border-color: var(--danger);
  }
  .zone.disabled {
    background: var(--surface-muted);
    border-color: var(--border);
    color: var(--text-disabled);
  }
  .row {
    display: flex;
  }
  .busy {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    min-height: 0;
    margin: 0;
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .busy:empty {
    display: none;
  }
  .spinner {
    width: 14px;
    height: 14px;
    border: 2px solid var(--border);
    border-top-color: var(--primary);
    border-radius: 50%;
    animation: spin 0.8s linear infinite;
  }
  @keyframes spin {
    to {
      transform: rotate(360deg);
    }
  }
  @media (prefers-reduced-motion: reduce) {
    .spinner {
      animation: none;
    }
  }
  .ready {
    display: flex;
    align-items: flex-start;
    gap: var(--space-4);
    padding: var(--space-3);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface-muted);
  }
  .preview {
    width: 160px;
    height: auto;
    max-height: 110px;
    object-fit: contain;
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    background: var(--surface);
    flex: none;
  }
  .side {
    display: grid;
    gap: var(--space-2);
    min-width: 0;
  }
  .ok {
    margin: 0;
    font-weight: 600;
  }
  .note {
    margin: 0;
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .buttons {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2);
  }
  .error {
    display: flex;
    align-items: flex-start;
    gap: var(--space-2);
    margin: 0;
    padding: var(--space-2) var(--space-3);
    border-radius: var(--radius-control);
    background: var(--danger-surface);
    color: var(--danger);
    font: var(--text-sm);
  }
  @media (max-width: 520px) {
    .ready {
      flex-direction: column;
    }
  }
</style>
