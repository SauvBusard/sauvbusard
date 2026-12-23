<script lang="ts">
  import { onDestroy } from 'svelte';
  import CopyIcon from '@lucide/svelte/icons/copy';
  import KeyRoundIcon from '@lucide/svelte/icons/key-round';
  import { api } from '../../lib/api';
  import { useQuery } from '../../lib/data/index.svelte';
  import { session } from '../../lib/session/index.svelte';
  import Badge from '../../lib/ui/Badge.svelte';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Checkbox from '../../lib/ui/Checkbox.svelte';
  import ConfirmDialog from '../../lib/ui/ConfirmDialog.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatDate, formatDateTime } from '../../lib/ui/format';
  import Select from '../../lib/ui/Select.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import FormError from './FormError.svelte';
  import Section from './Section.svelte';
  import { activeCount, canWrite, createMessage, EXPIRY_CHOICES, isActive, MAX_TOKENS, NAME_MAX, tokensApi, validName, type AccessToken, type CreatedToken } from './tokens';
  import { problemMessage } from '../../lib/session/problem';
  import { TID } from './testids';

  const tokens = tokensApi(api);
  const query = useQuery(
    () => 'me:tokens',
    (signal) => tokens.list(signal),
  );
  const list = $derived(query.data ?? []);
  const active = $derived(activeCount(list));
  const full = $derived(active >= MAX_TOKENS);
  const mfa = $derived(session.me?.totp_enabled ?? false);

  let creating = $state(false);
  let name = $state('');
  let expiry = $state('90');
  let write = $state(false);
  let password = $state('');
  let code = $state('');
  let busy = $state(false);
  let error = $state<string | null>(null);
  let created = $state<CreatedToken | null>(null);

  let revoking = $state<AccessToken | null>(null);
  let revokeOpen = $state(false);
  let revokeBusy = $state(false);

  function wipe() {
    name = '';
    expiry = '90';
    write = false;
    password = '';
    code = '';
    created = null;
    error = null;
  }

  onDestroy(wipe);

  function openCreate() {
    wipe();
    creating = true;
  }

  function closeCreate() {
    creating = false;
  }

  const ready = $derived(validName(name) && password !== '' && (!mfa || code !== ''));

  async function create() {
    if (busy || !ready) return;
    busy = true;
    error = null;
    try {
      created = await tokens.create(name, Number(expiry), { password, code: mfa ? code : undefined }, write);
      password = '';
      code = '';
      await query.refresh();
    } catch (e) {
      error = createMessage(e);
    } finally {
      busy = false;
    }
  }

  async function copy() {
    if (!created) return;
    try {
      await navigator.clipboard.writeText(created.token);
      toast('Jeton copié.', { tone: 'success' });
    } catch {
      toast('Impossible de copier : sélectionnez le jeton à la main.', { tone: 'error' });
    }
  }

  function ask(token: AccessToken) {
    revoking = token;
    revokeOpen = true;
  }

  async function revoke() {
    const target = revoking;
    if (!target) return;
    revokeBusy = true;
    try {
      await tokens.revoke(target.id);
      toast('Jeton révoqué.', { tone: 'success' });
      await query.refresh();
    } catch (e) {
      toast(problemMessage(e), { tone: 'error' });
    } finally {
      revokeBusy = false;
    }
  }
</script>

<Section
  title="Jetons d’accès"
  description="Pour l’assistant MCP et vos scripts : un jeton donne accès en lecture aux données d’analyse et, seulement si vous le cochez à la création, à la modification de vos propres données. Jamais à votre compte ni à sa sécurité."
  testid={TID.tokens.section}
>
  {#snippet aside()}
    <Button size="sm" variant="primary" disabled={full || !query.data} onclick={openCreate} testid={TID.tokens.create}>Créer un jeton</Button>
  {/snippet}

  {#if full}
    <Banner tone="info" testid={TID.tokens.limit}>Vous avez atteint la limite de {MAX_TOKENS} jetons actifs : révoquez-en un pour en créer un nouveau.</Banner>
  {/if}

  {#if query.error && !query.data}
    <ErrorState message="Les jetons n’ont pas pu être chargés." onretry={() => query.refresh()} testid={TID.tokens.loadError} />
  {:else if !query.data}
    <Skeleton variant="rows" rows={2} />
  {:else if list.length === 0}
    <EmptyState title="Aucun jeton" text="Créez un jeton pour connecter l’assistant MCP ou un script à vos données d’analyse." icon={KeyRoundIcon} testid={TID.tokens.empty} />
  {:else}
    <div class="sb-table-wrap bleed">
      <table class="sb-table" aria-label="Jetons d’accès" data-testid={TID.tokens.list}>
        <thead>
          <tr>
            <th>Nom</th><th class="when">Créé le</th><th class="when">Expire le</th><th class="when">Dernier usage</th><th class="act"><span class="sr-only">Action</span></th>
          </tr>
        </thead>
        <tbody>
          {#each list as item (item.id)}
            <tr data-testid={TID.tokens.row(item.id)}>
              <td>
                {item.name}
                {#if canWrite(item)}<Badge tone="warning" testid={TID.tokens.scope(item.id)}>Modification</Badge>{:else}<Badge tone="neutral" testid={TID.tokens.scope(item.id)}>Lecture seule</Badge>{/if}
                {#if !isActive(item)}<Badge tone="neutral">Expiré</Badge>{/if}
              </td>
              <td class="when tnum">{formatDate(item.created_at)}</td>
              <td class="when tnum">{formatDate(item.expires_at)}</td>
              <td class="when tnum" title={item.last_used_at ? formatDateTime(item.last_used_at) : undefined}>{item.last_used_at ? formatDate(item.last_used_at) : 'Jamais'}</td>
              <td class="act">
                <Button size="sm" variant="quiet" onclick={() => ask(item)} testid={TID.tokens.revoke(item.id)} aria-label="Révoquer le jeton {item.name}">Révoquer</Button>
              </td>
            </tr>
          {/each}
        </tbody>
      </table>
    </div>
  {/if}
</Section>

<Dialog
  bind:open={creating}
  title={created ? 'Votre jeton' : 'Créer un jeton d’accès'}
  description={created ? undefined : 'Confirmez votre identité pour créer un jeton d’accès aux données d’analyse.'}
  width={520}
  {busy}
  closable={!created}
  testid={TID.tokens.dialog}
  onclose={wipe}
>
  {#if created}
    <div class="secret-view">
      <Banner tone="warning">Ce jeton ne sera plus jamais affiché. Copiez-le maintenant et gardez-le comme un mot de passe : il donne accès aux données d’analyse{canWrite(created) ? ' et permet de modifier vos données' : ''}.</Banner>
      <div class="secret-row">
        <code class="secret" data-testid={TID.tokens.secret}>{created.token}</code>
        <Button size="sm" icon={CopyIcon} onclick={copy} testid={TID.tokens.copy} data-autofocus>Copier</Button>
      </div>
      <p class="muted">Jeton « {created.name} », valable jusqu’au {formatDate(created.expires_at)}.</p>
    </div>
  {:else}
    <form class="stack" id="token-create" onsubmit={(e) => { e.preventDefault(); void create(); }}>
      <FormError message={error} testid={TID.tokens.error} />
      <TextField label="Nom" bind:value={name} maxlength={NAME_MAX} help="Par exemple : assistant MCP, script d’analyse." testid={TID.tokens.name} required data-autofocus />
      <Select label="Durée de validité" bind:value={expiry} options={EXPIRY_CHOICES} testid={TID.tokens.expiry} />
      <Checkbox
        bind:checked={write}
        label="Autoriser la modification de mes données (MCP)"
        help="Sans cette case, le jeton est en lecture seule."
        testid={TID.tokens.write}
      />
      {#if write}
        <Banner tone="warning" testid={TID.tokens.writeWarning}>
          Avec ce jeton, un assistant d’IA pourra créer, modifier et mettre à la corbeille vos observations et vos nids, avec vos droits dans l’application
          (ceux de votre secteur si vous êtes coordinateur). Il n’accède jamais à votre compte, à votre mot de passe, à la double authentification ni à
          l’administration. Chaque modification est inscrite dans votre journal de sécurité. Ne le donnez qu’à un assistant en qui vous avez confiance et
          vérifiez chaque modification qu’il propose.
        </Banner>
      {/if}
      <TextField label="Mot de passe" type="password" bind:value={password} autocomplete="current-password" testid={TID.tokens.password} required />
      {#if mfa}
        <TextField label="Code de l’application" bind:value={code} autocomplete="one-time-code" mono testid={TID.tokens.code} required />
      {/if}
    </form>
  {/if}
  {#snippet footer()}
    {#if created}
      <Button variant="primary" onclick={closeCreate} testid={TID.tokens.done}>J’ai copié le jeton</Button>
    {:else}
      <Button variant="secondary" disabled={busy} onclick={closeCreate}>Annuler</Button>
      <Button type="submit" form="token-create" variant="primary" loading={busy} disabled={!ready} testid={TID.tokens.submit}>Créer le jeton</Button>
    {/if}
  {/snippet}
</Dialog>

<ConfirmDialog
  bind:open={revokeOpen}
  title="Révoquer ce jeton"
  message={`Le jeton « ${revoking?.name ?? ''} » cessera de fonctionner immédiatement : les scripts et assistants qui l’utilisent perdront l’accès.`}
  confirmLabel="Révoquer"
  danger
  busy={revokeBusy}
  onconfirm={revoke}
  testid={TID.tokens.confirm}
/>

<style>
  .stack,
  .secret-view {
    display: grid;
    gap: var(--space-3);
  }
  .secret-row {
    display: flex;
    align-items: center;
    gap: var(--space-2);
  }
  .secret {
    flex: 1;
    min-width: 0;
    padding: var(--space-2) var(--space-3);
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    background: var(--surface-muted);
    overflow-wrap: anywhere;
    user-select: all;
  }
  .muted {
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .bleed {
    margin: calc(-1 * var(--space-4));
    border: 0;
    border-radius: 0;
  }
  .bleed :global(th:first-child),
  .bleed :global(td:first-child) {
    padding-left: var(--space-4);
  }
  .bleed :global(th:last-child),
  .bleed :global(td:last-child) {
    padding-right: var(--space-4);
  }
  .act {
    text-align: right;
    width: 1%;
    white-space: nowrap;
  }
  td :global(.badge) {
    margin-left: var(--space-2);
  }
</style>
