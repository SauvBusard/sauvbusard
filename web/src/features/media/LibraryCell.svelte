<script lang="ts">
  import MediaThumb from '../../lib/media/MediaThumb.svelte';
  import { formatDuration } from '../../lib/media/lightboxState';
  import { mediaId, type MediaItem } from '../../lib/media/types';
  import Tooltip from '../../lib/ui/Tooltip.svelte';
  import { captionOf } from './logic';
  import { TID } from './testids';

  let {
    item,
    mine,
    on,
    tabbable,
    selecting,
    onopen,
    onfocus,
    ontoggle,
  }: {
    item: MediaItem;
    mine: boolean;
    on: boolean;
    tabbable: boolean;
    selecting: boolean;
    onopen: (event: MouseEvent) => void;
    onfocus: () => void;
    ontoggle: () => void;
  } = $props();

  const id = $derived(mediaId(item));
  const caption = $derived(captionOf(item.parent_label));
  const duration = $derived(item.kind === 'video' ? formatDuration(item.video?.duration_ms) : null);
</script>

<div class={['cell', { on }]}>
  <button
    type="button"
    class="open"
    data-media-id={id}
    tabindex={tabbable ? 0 : -1}
    aria-label={`${item.kind === 'video' ? 'Vidéo' : 'Photo'} : ${item.parent_label}${item.author_pseudonym && !item.author_hidden ? `, ${item.author_pseudonym}` : ''}`}
    onclick={onopen}
    {onfocus}
    data-testid={TID.item(id)}
  >
    <MediaThumb
      src={item.kind === 'photo' ? item.photo!.url_thumb : item.video!.url_poster_thumb}
      alt=""
      {duration}
      width={item.kind === 'photo' ? item.photo!.width : item.video!.poster_width}
      height={item.kind === 'photo' ? item.photo!.height : item.video!.poster_height}
    />
    <span class="caption" title={caption}>{caption}</span>
  </button>
  {#if mine}
    <input type="checkbox" class="pick" checked={on} onchange={ontoggle} aria-label={`Sélectionner : ${caption}`} data-testid={TID.select(id)} />
  {:else if selecting}
    <Tooltip text="Vous ne pouvez mettre à la corbeille que vos médias." placement="top">
      <input type="checkbox" class="pick" disabled aria-label="Sélection impossible : média d’un autre auteur" />
    </Tooltip>
  {/if}
</div>

<style>
  .cell {
    position: relative;
    min-width: 0;
  }
  .open {
    display: grid;
    gap: var(--space-1);
    width: 100%;
    padding: 0;
    border: 0;
    background: none;
    color: inherit;
    text-align: start;
    cursor: pointer;
  }
  .open :global(.thumb) {
    aspect-ratio: 4 / 3 !important;
    border-radius: var(--radius-control);
    border: 1px solid var(--border);
  }
  .open :global(img) {
    object-fit: cover;
  }
  .open:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 2px;
    border-radius: var(--radius-control);
  }
  .open:hover :global(.thumb) {
    border-color: var(--control-border);
  }
  .on .open :global(.thumb) {
    outline: 3px solid var(--primary);
    outline-offset: -3px;
  }
  .caption {
    font: var(--text-sm);
    color: var(--text-muted);
    overflow-wrap: anywhere;
  }
  .pick {
    position: absolute;
    inset-block-start: var(--space-2);
    inset-inline-start: var(--space-2);
    width: 18px;
    height: 18px;
    margin: 0;
    accent-color: var(--primary-fill);
    opacity: 0;
    cursor: pointer;
  }
  .pick:disabled {
    cursor: not-allowed;
  }
  .cell:hover .pick,
  .cell:focus-within .pick,
  .cell.on .pick {
    opacity: 1;
  }
</style>
