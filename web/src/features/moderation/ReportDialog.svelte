<script lang="ts">
  import { ApiError } from '../../lib/api';
  import { session } from '../../lib/session/index.svelte';
  import { fullReference, loadFullReference } from '../../lib/table/reference.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import Field from '../../lib/ui/Field.svelte';
  import { formatInt } from '../../lib/ui/format';
  import { uuidv7 } from '../entry/ids';
  import { sendReport } from './api';
  import { clampComment, COMMENT_MAX, REASONS, reportBody, reportErrorMessage, validateComment, type ReportReason, type ReportTargetType } from './logic';
  import { MOD } from './testids';

  let {
    target,
    onfinish,
    onblock,
  }: {
    target: { type: ReportTargetType; id: string; authorId?: string | null; label?: string };
    onfinish: (sent: boolean) => void;
    onblock: (userId: string) => Promise<boolean>;
  } = $props();

  const TITLES: Record<ReportTargetType, string> = {
    observation: 'Signaler cette observation',
    nest: 'Signaler ce nid',
    photo: 'Signaler cette photo',
    video: 'Signaler cette vidéo',
    user: 'Signaler ce profil',
  };

  let open = $state(true);
  let reason = $state<ReportReason | ''>('');
  let comment = $state('');
  let commentError = $state<string | null>(null);
  let failure = $state<string | null>(null);
  let busy = $state(false);
  let sent = $state(false);
  let blocked = $state(false);
  let blocking = $state(false);
  const requestId = uuidv7();

  void loadFullReference();
  const reasons = $derived(
    REASONS.map((r) => ({ code: r.code, label: fullReference.value?.report_reasons?.find((x) => x.code === r.code)?.label_fr ?? r.label })),
  );
  const hours = $derived((fullReference.value as { moderation_response_hours?: number } | null)?.moderation_response_hours ?? 24);
  const canBlock = $derived(!!target.authorId && target.authorId !== session.me?.id);

  $effect(() => {
    const clamped = clampComment(comment);
    if (clamped !== comment) comment = clamped;
  });
  $effect(() => {
    void reason;
    void comment;
    commentError = null;
  });

  async function submit() {
    if (!reason || busy) return;
    const invalid = validateComment(reason, comment);
    if (invalid) {
      commentError = invalid;
      return;
    }
    busy = true;
    failure = null;
    try {
      await sendReport(reportBody(requestId, target, reason, comment));
      sent = true;
    } catch (e) {
      failure = e instanceof ApiError ? reportErrorMessage(e.status, e.code) : reportErrorMessage(0, 'network');
    } finally {
      busy = false;
    }
  }

  async function blockToo() {
    if (!target.authorId || blocking) return;
    blocking = true;
    blocked = await onblock(target.authorId);
    blocking = false;
  }
</script>

<Dialog bind:open title={TITLES[target.type]} description={target.label} width={480} {busy} testid={MOD.report.dialog} onclose={() => onfinish(sent)}>
  {#if sent}
    <div class="done" data-testid={MOD.report.done} role="status">
      <p class="msg">Signalement envoyé. Un administrateur l’examinera sous {formatInt(hours)} h.</p>
      {#if canBlock}
        <p class="hint">Vous ne voulez plus voir les contenus de cette personne ? Elle n’en sera jamais prévenue.</p>
        <Button disabled={blocked} loading={blocking} onclick={blockToo} testid={MOD.report.blockToo}>{blocked ? 'Utilisateur masqué' : 'Masquer aussi cet utilisateur'}</Button>
      {/if}
    </div>
  {:else}
    <form id="report-form" onsubmit={(e) => { e.preventDefault(); void submit(); }}>
      <fieldset>
        <legend>Motif</legend>
        {#each reasons as item (item.code)}
          <label class="option">
            <input type="radio" name="report-reason" value={item.code} bind:group={reason} disabled={busy} data-testid={MOD.report.reason(item.code)} />
            <span>{item.label}</span>
          </label>
        {/each}
      </fieldset>
      <Field id="report-comment" label="Commentaire" required={reason === 'other'} error={commentError} testid={MOD.report.comment}>
        {#snippet children({ describedby, invalid })}
          <textarea
            id="report-comment"
            rows="4"
            bind:value={comment}
            disabled={busy}
            aria-describedby={describedby}
            aria-invalid={invalid || undefined}
            data-testid={MOD.report.comment}
            placeholder={reason === 'other' ? 'Décrivez le problème' : 'Facultatif'}
          ></textarea>
        {/snippet}
      </Field>
      <p class="counter tnum" data-testid={MOD.report.counter} aria-live="polite">{comment.length}/{COMMENT_MAX}</p>
      {#if failure}<p class="failure" role="alert" data-testid={MOD.report.error}>{failure}</p>{/if}
    </form>
  {/if}
  {#snippet footer()}
    {#if sent}
      <Button variant="primary" onclick={() => (open = false)} testid={MOD.report.close} data-autofocus>Fermer</Button>
    {:else}
      <Button variant="secondary" disabled={busy} onclick={() => (open = false)}>Annuler</Button>
      <Button variant="primary" type="submit" form="report-form" loading={busy} disabled={!reason} testid={MOD.report.submit}>Envoyer</Button>
    {/if}
  {/snippet}
</Dialog>

<style>
  form {
    display: grid;
    gap: var(--space-3);
  }
  fieldset {
    display: grid;
    gap: var(--space-1);
    margin: 0;
    padding: 0;
    border: 0;
  }
  legend {
    margin-bottom: var(--space-2);
    font-weight: 600;
  }
  .option {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    min-height: 32px;
    padding: 0 var(--space-2);
    border-radius: var(--radius-control);
    cursor: pointer;
  }
  .option:hover {
    background: var(--surface-muted);
  }
  .option input {
    margin: 0;
    accent-color: var(--primary-fill);
  }
  textarea {
    width: 100%;
    padding: 6px var(--space-2);
    border: 1px solid var(--control-border);
    border-radius: var(--radius-control);
    background: var(--surface);
    color: var(--text);
    font: var(--text-md);
    resize: vertical;
  }
  textarea:focus-visible {
    outline: 2px solid var(--focus);
    border-color: var(--focus);
  }
  textarea[aria-invalid='true'] {
    border-color: var(--danger);
  }
  .counter {
    margin-top: calc(var(--space-2) * -1);
    text-align: right;
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .failure {
    color: var(--danger);
  }
  .done {
    display: grid;
    gap: var(--space-3);
    justify-items: start;
  }
  .msg {
    font-weight: 600;
  }
  .hint {
    color: var(--text-muted);
  }
</style>
