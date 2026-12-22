<script lang="ts">
  import RotateCcwIcon from '@lucide/svelte/icons/rotate-ccw';
  import RotateCwIcon from '@lucide/svelte/icons/rotate-cw';
  import Button from '../ui/Button.svelte';
  import Dialog from '../ui/Dialog.svelte';
  import {
    brightnessFilter,
    dragCrop,
    isIdentity,
    NO_EDIT,
    nudgeCrop,
    resizeCropByKey,
    rotate,
    rotatedSize,
    type CropBox,
    type CropHandle,
    type PhotoEdit,
  } from './imageEdit';
  import { ED } from './ids';

  let {
    open = $bindable(false),
    bitmap,
    initial = NO_EDIT,
    ondone,
  }: {
    open?: boolean;
    bitmap: ImageBitmap | null;
    initial?: PhotoEdit;
    ondone: (edit: PhotoEdit) => void;
  } = $props();

  const INSET: CropBox = { x: 0.06, y: 0.06, w: 0.88, h: 0.88 };

  let rotation = $state<PhotoEdit['rotation']>(0);
  let brightness = $state(0);
  let box = $state<CropBox>({ ...INSET });
  let touched = $state(false);
  let canvas = $state<HTMLCanvasElement>();
  let stage = $state<HTMLDivElement>();
  let drag: { handle: CropHandle; x: number; y: number; box: CropBox } | null = null;

  $effect(() => {
    if (!open) return;
    rotation = initial.rotation;
    brightness = initial.brightness;
    touched = initial.crop !== null;
    box = initial.crop ? { ...initial.crop } : { ...INSET };
  });

  const view = $derived(bitmap ? rotatedSize(bitmap.width, bitmap.height, rotation) : { width: 4, height: 3 });
  const fit = $derived(Math.min(1, 520 / view.width, 380 / view.height));
  const cw = $derived(Math.max(1, Math.round(view.width * fit)));
  const ch = $derived(Math.max(1, Math.round(view.height * fit)));

  $effect(() => {
    if (!canvas || !bitmap) return;
    const w = cw;
    const h = ch;
    canvas.width = w;
    canvas.height = h;
    const ctx = canvas.getContext('2d')!;
    ctx.clearRect(0, 0, w, h);
    ctx.filter = brightnessFilter(brightness);
    ctx.save();
    ctx.translate(w / 2, h / 2);
    ctx.rotate((rotation * Math.PI) / 180);
    const dw = rotation === 90 || rotation === 270 ? h : w;
    const dh = rotation === 90 || rotation === 270 ? w : h;
    ctx.drawImage(bitmap, -dw / 2, -dh / 2, dw, dh);
    ctx.restore();
  });

  function turn(step: 90 | -90) {
    rotation = rotate(rotation, step);
    box = touched ? { x: 0.06, y: 0.06, w: 0.88, h: 0.88 } : { ...INSET };
    touched = false;
  }

  function begin(event: PointerEvent, handle: CropHandle) {
    drag = { handle, x: event.clientX, y: event.clientY, box: { ...box } };
    (event.currentTarget as HTMLElement).setPointerCapture(event.pointerId);
    event.stopPropagation();
  }

  function move(event: PointerEvent) {
    if (!drag) return;
    box = dragCrop(drag.box, drag.handle, (event.clientX - drag.x) / cw, (event.clientY - drag.y) / ch);
    touched = true;
  }

  function end() {
    drag = null;
  }

  function onkey(event: KeyboardEvent) {
    const next = event.ctrlKey || event.metaKey ? resizeCropByKey(box, event.key, event.shiftKey) : nudgeCrop(box, event.key, event.shiftKey);
    if (!next) return;
    event.preventDefault();
    box = next;
    touched = true;
  }

  function reset() {
    rotation = 0;
    brightness = 0;
    box = { ...INSET };
    touched = false;
  }

  function done() {
    const edit: PhotoEdit = { rotation, brightness, crop: touched ? box : null };
    open = false;
    ondone(isIdentity(edit) ? { ...NO_EDIT } : edit);
  }

  const handles: { id: CropHandle; label: string }[] = [
    { id: 'nw', label: 'coin haut gauche' },
    { id: 'n', label: 'bord haut' },
    { id: 'ne', label: 'coin haut droit' },
    { id: 'e', label: 'bord droit' },
    { id: 'se', label: 'coin bas droit' },
    { id: 's', label: 'bord bas' },
    { id: 'sw', label: 'coin bas gauche' },
    { id: 'w', label: 'bord gauche' },
  ];
</script>

<Dialog bind:open title="Retoucher la photo" width={820} testid={ED.screen}>
  <div class="editor">
    <div class="work">
      <div class="stage" bind:this={stage} style:width="{cw}px" style:height="{ch}px" data-testid={ED.preview} data-rotation={rotation} data-brightness={brightness}>
        <canvas bind:this={canvas}></canvas>
        <!-- svelte-ignore a11y_no_noninteractive_tabindex, a11y_no_noninteractive_element_interactions -->
        <div
          class="crop"
          role="application"
          tabindex="0"
          aria-label="Zone de recadrage. Flèches : déplacer. Ctrl + flèches : redimensionner."
          data-testid={ED.crop}
          data-touched={touched}
          data-box={`${box.x.toFixed(3)},${box.y.toFixed(3)},${box.w.toFixed(3)},${box.h.toFixed(3)}`}
          style:left="{box.x * 100}%"
          style:top="{box.y * 100}%"
          style:width="{box.w * 100}%"
          style:height="{box.h * 100}%"
          onkeydown={onkey}
          onpointerdown={(e) => begin(e, 'move')}
          onpointermove={move}
          onpointerup={end}
          onpointercancel={end}
        >
          {#each handles as h (h.id)}
            <span
              class="grip {h.id}"
              role="presentation"
              title={h.label}
              onpointerdown={(e) => begin(e, h.id)}
              onpointermove={move}
              onpointerup={end}
              onpointercancel={end}
            ></span>
          {/each}
        </div>
      </div>
    </div>
    <div class="side">
      <div class="group">
        <span class="lbl">Rotation</span>
        <div class="row">
          <Button size="sm" icon={RotateCcwIcon} onclick={() => turn(-90)} testid={ED.rotateBack}>Gauche</Button>
          <Button size="sm" icon={RotateCwIcon} onclick={() => turn(90)} testid={ED.rotate}>Droite</Button>
        </div>
      </div>
      <div class="group">
        <label class="lbl" for="editor-brightness">Luminosité <span class="tnum">{brightness > 0 ? '+' : ''}{brightness} %</span></label>
        <input id="editor-brightness" type="range" min="-60" max="60" step="5" bind:value={brightness} data-testid={ED.brightness} />
      </div>
      <p class="hint">Recadrage : faites glisser la zone et ses poignées, ou utilisez les flèches (Ctrl + flèches pour redimensionner, Maj pour aller plus vite).</p>
      <p class="hint">Rien ne change tant que vous ne touchez pas à la zone de recadrage.</p>
    </div>
  </div>
  {#snippet footer()}
    <Button variant="quiet" onclick={reset} testid={ED.reset}>Réinitialiser</Button>
    <span class="spacer"></span>
    <Button onclick={() => (open = false)} testid={ED.cancel}>Annuler</Button>
    <Button variant="primary" onclick={done} testid={ED.done}>Valider</Button>
  {/snippet}
</Dialog>

<style>
  .editor {
    display: grid;
    grid-template-columns: minmax(0, 1fr) 220px;
    gap: var(--space-4);
  }
  .work {
    display: grid;
    place-items: center;
    min-height: 300px;
    padding: var(--space-3);
    background: var(--surface-muted);
    border-radius: var(--radius-card);
  }
  .stage {
    position: relative;
    user-select: none;
  }
  canvas {
    display: block;
    width: 100%;
    height: 100%;
  }
  .crop {
    position: absolute;
    box-sizing: border-box;
    border: 2px solid var(--accent);
    box-shadow: 0 0 0 9999px rgb(15 26 33 / 0.5);
    cursor: move;
    touch-action: none;
  }
  .crop:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 2px;
  }
  .grip {
    position: absolute;
    width: 12px;
    height: 12px;
    margin: -6px;
    background: var(--accent);
    border: 1px solid #0f1a21;
    border-radius: 2px;
    touch-action: none;
  }
  .nw { left: 0; top: 0; cursor: nwse-resize; }
  .n { left: 50%; top: 0; cursor: ns-resize; }
  .ne { left: 100%; top: 0; cursor: nesw-resize; }
  .e { left: 100%; top: 50%; cursor: ew-resize; }
  .se { left: 100%; top: 100%; cursor: nwse-resize; }
  .s { left: 50%; top: 100%; cursor: ns-resize; }
  .sw { left: 0; top: 100%; cursor: nesw-resize; }
  .w { left: 0; top: 50%; cursor: ew-resize; }
  .side {
    display: grid;
    align-content: start;
    gap: var(--space-4);
  }
  .group {
    display: grid;
    gap: var(--space-2);
  }
  .lbl {
    font: var(--text-sm);
    font-weight: 600;
    color: var(--text);
  }
  .row {
    display: flex;
    gap: var(--space-2);
  }
  input[type='range'] {
    width: 100%;
    accent-color: var(--primary-fill);
  }
  .hint {
    margin: 0;
    color: var(--text-muted);
    font: var(--text-xs);
  }
  .spacer {
    flex: 1;
  }
</style>
