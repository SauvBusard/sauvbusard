<script lang="ts">
  import CameraIcon from '@lucide/svelte/icons/camera';
  import ImagePlusIcon from '@lucide/svelte/icons/image-plus';
  import SendIcon from '@lucide/svelte/icons/send';
  import VideoIcon from '@lucide/svelte/icons/video';
  import XIcon from '@lucide/svelte/icons/x';
  import { untrack } from 'svelte';
  import { apiUrl } from '../../lib/api';
  import { photoEncoder } from '../../lib/media/encoder';
  import { authorizedFetch, session } from '../../lib/session/index.svelte';
  import { router } from '../../app/router.svelte';
  import { resolvedTheme } from '../../app/prefs.svelte';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Checkbox from '../../lib/ui/Checkbox.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import IconButton from '../../lib/ui/IconButton.svelte';
  import RadioGroup from '../../lib/ui/RadioGroup.svelte';
  import TextArea from '../../lib/ui/TextArea.svelte';
  import { feedback } from './bus.svelte';
  import { buildContext, type FeedbackContext } from './context';
  import { logText } from './logbuffer';
  import { CATEGORIES, FEEDBACK_TEXT, MAX_DESCRIPTION, MAX_PHOTOS, MAX_STEPS, MAX_VIDEO_BYTES, feedbackError, previewFeedback, sendFeedback, type FeedbackCategory, type FeedbackCreated, type FeedbackDraft, type FeedbackPreview } from './request';
  import { sanitizeLogs, sanitizeText } from './sanitize';
  import { FB } from './testids';

  type Shot = { blob: Blob; url: string };

  let category = $state<string>('bug');
  let description = $state('');
  let steps = $state('');
  let withLogs = $state(true);
  let screenshot = $state<Shot | null>(null);
  let photos = $state<Shot[]>([]);
  let video = $state<{ blob: File; name: string } | null>(null);
  let context = $state<FeedbackContext>({});
  let logs = $state('');
  let id = $state('');
  let busy = $state(false);
  let encoding = $state(0);
  let error = $state<string | null>(null);
  let done = $state<FeedbackCreated | null>(null);
  let previewOpen = $state(false);
  let preview = $state<FeedbackPreview | null>(null);
  let previewError = $state<string | null>(null);
  let previewLoading = $state(false);
  let screenshotInput = $state<HTMLInputElement>();
  let photoInput = $state<HTMLInputElement>();
  let videoInput = $state<HTMLInputElement>();

  const names = $derived([session.me?.pseudonym, session.me?.display_name].filter((n): n is string => !!n));
  const photoCount = $derived(photos.length + (screenshot ? 1 : 0));
  const canSend = $derived(description.trim().length > 0 && !busy && encoding === 0);

  function reset() {
    for (const s of [screenshot, ...photos]) if (s) URL.revokeObjectURL(s.url);
    category = 'bug';
    description = '';
    steps = '';
    withLogs = true;
    screenshot = null;
    photos = [];
    video = null;
    error = null;
    done = null;
    previewOpen = false;
    preview = null;
    previewError = null;
    busy = false;
    id = crypto.randomUUID();
    context = buildContext(
      {
        version: import.meta.env.VITE_APP_VERSION ?? 'dev',
        userAgent: navigator.userAgent,
        platformHint: (navigator as Navigator & { userAgentData?: { platform?: string } }).userAgentData?.platform ?? null,
        width: window.innerWidth,
        height: window.innerHeight,
        dpr: window.devicePixelRatio || 1,
        locale: navigator.language,
        theme: resolvedTheme(),
        online: navigator.onLine,
        route: router.match?.def.path ?? null,
      },
      names,
    );
    logs = sanitizeLogs(logText(), names);
  }

  let wasOpen = false;
  $effect(() => {
    if (feedback.open && !wasOpen) untrack(reset);
    wasOpen = feedback.open;
  });

  async function encode(file: File): Promise<Shot | null> {
    encoding++;
    try {
      const out = await photoEncoder().encodePhoto(file);
      const blob = new Blob([out.full.bytes as BlobPart], { type: 'image/jpeg' });
      return { blob, url: URL.createObjectURL(blob) };
    } catch {
      error = 'Image illisible : choisissez une autre image.';
      return null;
    } finally {
      encoding--;
    }
  }

  async function pickScreenshot(files: FileList | null) {
    const file = files?.[0];
    if (!file) return;
    error = null;
    const shot = await encode(file);
    if (!shot) return;
    if (screenshot) URL.revokeObjectURL(screenshot.url);
    screenshot = shot;
    if (photos.length + 1 > MAX_PHOTOS) photos = photos.slice(0, MAX_PHOTOS - 1);
  }

  async function pickPhotos(files: FileList | null) {
    error = null;
    for (const file of Array.from(files ?? []).slice(0, MAX_PHOTOS - photoCount)) {
      const shot = await encode(file);
      if (shot && photos.length + (screenshot ? 1 : 0) < MAX_PHOTOS) photos = [...photos, shot];
    }
  }

  function pickVideo(files: FileList | null) {
    const file = files?.[0];
    if (!file) return;
    error = null;
    if (file.type && file.type !== 'video/mp4') {
      error = 'Vidéo au format MP4 seulement.';
      return;
    }
    if (file.size > MAX_VIDEO_BYTES) {
      error = 'Vidéo trop lourde (16 Mo au plus).';
      return;
    }
    video = { blob: file, name: file.name };
  }

  function removeScreenshot() {
    if (screenshot) URL.revokeObjectURL(screenshot.url);
    screenshot = null;
  }

  function removePhoto(i: number) {
    URL.revokeObjectURL(photos[i]!.url);
    photos = photos.filter((_, j) => j !== i);
  }

  function draft(): FeedbackDraft {
    return {
      id,
      category: category as FeedbackCategory,
      description: sanitizeText(description, names),
      steps: sanitizeText(steps, names),
      context,
      logs: withLogs && logs ? logs : null,
      photos: [...(screenshot ? [screenshot.blob] : []), ...photos.map((p) => p.blob)],
      video: video?.blob ?? null,
    };
  }

  $effect(() => {
    if (!previewOpen || !feedback.open || done) return;
    const next = draft();
    if (!next.description.trim()) {
      preview = null;
      previewError = 'Décrivez d’abord le problème ou l’idée.';
      return;
    }
    const controller = new AbortController();
    const timer = setTimeout(async () => {
      previewLoading = true;
      try {
        preview = await previewFeedback(next, authorizedFetch, apiUrl('/feedback/preview'), controller.signal);
        previewError = null;
      } catch (e) {
        if (e instanceof DOMException && e.name === 'AbortError') return;
        previewError = feedbackError(e);
      } finally {
        if (!controller.signal.aborted) previewLoading = false;
      }
    }, 300);
    return () => {
      clearTimeout(timer);
      controller.abort();
    };
  });

  async function send() {
    if (!canSend) return;
    busy = true;
    error = null;
    try {
      done = await sendFeedback(draft(), authorizedFetch, apiUrl('/feedback'));
    } catch (e) {
      error = feedbackError(e);
    } finally {
      busy = false;
    }
  }
</script>

<Dialog bind:open={feedback.open} title="Signaler un problème ou donner un avis" description="Votre retour devient un ticket public sur GitHub, sans votre pseudonyme ni positions." width={640} {busy} testid={FB.dialog}>
  {#if done}
    <div class="done" data-testid={FB.done}>
      <p role="status"><strong data-testid={FB.reference}>{FEEDBACK_TEXT.thanks(done.reference)}</strong></p>
      {#if done.url}<p><a href={done.url} target="_blank" rel="noopener noreferrer" data-external data-testid={FB.issueLink}>Voir le ticket</a></p>{/if}
    </div>
  {:else}
    <div class="form">
      <RadioGroup label="Catégorie" bind:value={category} options={CATEGORIES} testid={FB.category} />
      <TextArea label="Que se passe-t-il ?" bind:value={description} required rows={5} maxlength={MAX_DESCRIPTION} testid={FB.description} data-autofocus />
      <TextArea label="Étapes pour reproduire (facultatif)" bind:value={steps} rows={3} maxlength={MAX_STEPS} testid={FB.steps} />

      <section class="media" aria-label="Captures et médias">
        <div class="row">
          <Button size="sm" icon={CameraIcon} onclick={() => screenshotInput?.click()} disabled={busy} testid={FB.screenshotPick}>Joindre une capture de l’écran</Button>
          <Button size="sm" icon={ImagePlusIcon} onclick={() => photoInput?.click()} disabled={busy || photoCount >= MAX_PHOTOS} testid={FB.photoPick}>Ajouter une photo</Button>
          <Button size="sm" icon={VideoIcon} onclick={() => videoInput?.click()} disabled={busy || !!video} testid={FB.videoPick}>Ajouter une vidéo</Button>
          <span class="muted">{photoCount} / {MAX_PHOTOS} photos, {video ? 1 : 0} / 1 vidéo</span>
        </div>
        <input bind:this={screenshotInput} type="file" accept="image/*" hidden data-testid={FB.screenshotInput} onchange={(e) => { void pickScreenshot(e.currentTarget.files); e.currentTarget.value = ''; }} />
        <input bind:this={photoInput} type="file" accept="image/*" multiple hidden data-testid={FB.photoInput} onchange={(e) => { void pickPhotos(e.currentTarget.files); e.currentTarget.value = ''; }} />
        <input bind:this={videoInput} type="file" accept="video/mp4" hidden data-testid={FB.videoInput} onchange={(e) => { pickVideo(e.currentTarget.files); e.currentTarget.value = ''; }} />
        {#if screenshot}
          <div class="shot" data-testid={FB.screenshot}>
            <img src={screenshot.url} alt="Capture de l’écran jointe" />
            <p class="warn" data-testid={FB.screenshotWarning}>{FEEDBACK_TEXT.mediaReview}</p>
            <Button size="sm" variant="quiet" icon={XIcon} onclick={removeScreenshot} testid={FB.screenshotRemove}>Retirer la capture</Button>
          </div>
        {/if}
        {#if photos.length || video}<p class="muted" data-testid={FB.mediaNotice}>{FEEDBACK_TEXT.mediaReview}</p>{/if}
        {#if photos.length || video}
          <ul class="thumbs">
            {#each photos as p, i (p.url)}
              <li data-testid={FB.photo(i)}>
                <img src={p.url} alt="Photo {i + 1}" />
                <IconButton icon={XIcon} label="Retirer la photo {i + 1}" size="sm" onclick={() => removePhoto(i)} testid={FB.photoRemove(i)} />
              </li>
            {/each}
            {#if video}
              <li class="video" data-testid={FB.video}>
                <VideoIcon size={16} aria-hidden="true" /><span>Vidéo</span>
                <IconButton icon={XIcon} label="Retirer la vidéo" size="sm" onclick={() => (video = null)} testid={FB.videoRemove} />
              </li>
            {/if}
          </ul>
        {/if}
      </section>

      <Checkbox bind:checked={withLogs} label="Joindre le journal technique" help="Requêtes et erreurs récentes, sans identifiant, position, mot de passe ni contenu." testid={FB.logs} />
      <details class="preview" data-testid={FB.preview} bind:open={previewOpen}>
        <summary>Voir ce qui sera envoyé</summary>
        {#if previewError}
          <p class="muted" data-testid={FB.previewError}>{previewError}</p>
        {:else if preview}
          <h3>Titre</h3>
          <pre data-testid={FB.previewTitle}>{preview.title}</pre>
          <h3>Ticket public</h3>
          <pre data-testid={FB.previewBody} aria-busy={previewLoading}>{preview.body}</pre>
        {:else}
          <p class="muted">Préparation de l’aperçu…</p>
        {/if}
      </details>
      <p class="public" data-testid={FB.publicNotice}>{FEEDBACK_TEXT.public}</p>
      {#if error}<Banner tone="error" testid={FB.error}>{error}</Banner>{/if}
    </div>
  {/if}
  {#snippet footer()}
    {#if done}
      <Button variant="primary" onclick={() => (feedback.open = false)}>Fermer</Button>
    {:else}
      <Button variant="quiet" disabled={busy} onclick={() => (feedback.open = false)}>Annuler</Button>
      <Button variant="primary" icon={SendIcon} loading={busy || encoding > 0} disabled={!canSend} onclick={send} testid={FB.send}>Envoyer</Button>
    {/if}
  {/snippet}
</Dialog>

<style>
  .form {
    display: grid;
    gap: var(--space-4);
  }
  .media {
    display: grid;
    gap: var(--space-3);
  }
  .row {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: var(--space-2);
  }
  .muted {
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .shot {
    display: grid;
    grid-template-columns: 120px 1fr;
    gap: var(--space-2) var(--space-3);
    align-items: start;
    padding: var(--space-3);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--warning-surface);
  }
  .shot img {
    grid-row: span 2;
    width: 120px;
    max-height: 90px;
    object-fit: cover;
    border-radius: var(--radius-control);
  }
  .warn {
    color: var(--warning-text);
    font: var(--text-sm);
  }
  .thumbs {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2);
    margin: 0;
    padding: 0;
    list-style: none;
  }
  .thumbs li {
    display: inline-flex;
    align-items: center;
    gap: var(--space-1);
    padding: var(--space-1);
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
  }
  .thumbs img {
    width: 64px;
    height: 48px;
    object-fit: cover;
    border-radius: var(--radius-control);
  }
  .preview summary {
    cursor: pointer;
    font-weight: 600;
  }
  .preview h3 {
    margin: var(--space-3) 0 var(--space-1);
    font: 600 0.8125rem/1.25rem var(--font-sans);
  }
  .preview pre {
    max-height: 200px;
    margin: 0;
    padding: var(--space-2);
    overflow: auto;
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    background: var(--surface-muted);
    font: 0.75rem/1.4 var(--font-mono, monospace);
    white-space: pre-wrap;
    word-break: break-all;
  }
  .public {
    padding: var(--space-3);
    border-radius: var(--radius-card);
    background: var(--warning-surface);
    color: var(--warning-text);
    font-weight: 600;
  }
  .done {
    padding: var(--space-4) 0;
  }
</style>
